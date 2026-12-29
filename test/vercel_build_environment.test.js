const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const test = require('node:test');

const bash = process.platform === 'win32'
  ? 'C:/Program Files/Git/bin/bash.exe'
  : '/bin/bash';

function build(environment, migrationStatus = 0) {
  // Mock external commands: exercise the real build script without a DB or SDK.
  return spawnSync(bash, ['-c', `
    npm() { echo "npm $*"; return "$MIGRATION_STATUS"; }
    flutter() { echo "flutter $*"; }
    node() { echo "node $*"; }
    source scripts/vercel-build.sh
  `], {
    encoding: 'utf8',
    env: {
      ...process.env,
      VERCEL_ENV: environment,
      MIGRATION_STATUS: String(migrationStatus),
    },
  });
}

test('Preview migrates before building against the injected database', () => {
  const result = build('preview');
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
  assert.ok(result.stdout.startsWith('npm run db:migrate:votes\nnpm run db:migrate:seats\n'));
  assert.match(result.stdout, /flutter build web --debug/);
});

test('failed Preview migration prevents the Flutter build', () => {
  const result = build('preview', 1);
  assert.ifError(result.error);
  assert.equal(result.status, 1, result.stderr);
  assert.doesNotMatch(result.stdout, /flutter /);
});

for (const environment of ['production', 'development']) {
  test(`${environment} build does not run database migrations`, () => {
    const result = build(environment);
    assert.ifError(result.error);
    assert.equal(result.status, 0, result.stderr);
    assert.doesNotMatch(result.stdout, /npm /);
    assert.match(result.stdout, /flutter build web --release --no-pub/);
  });
}

test('Vercel build caches Flutter SDK and pub cache inside node_modules/.cache', () => {
  const result = spawnSync(bash, ['-c', `
    cp() { :; }
    real_git=$(type -P git)
    git() {
      if [ "$1" != "clone" ]; then
        "$real_git" "$@"
        return $?
      fi
      echo "git $*"
      local dest="\${@: -1}"
      mkdir -p "$dest/bin"
      init_repo "$dest"
      printf '#!/usr/bin/env bash\\necho "cached-flutter $*"\\n' > "$dest/bin/flutter"
      chmod +x "$dest/bin/flutter"
    }
    init_repo() {
      "$real_git" init -q "$1"
      "$real_git" -C "$1" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \\
        commit -q --allow-empty -m init
    }
    node() { echo "node $*"; }
    # Hide any system flutter so the Vercel SDK cache branch runs.
    command() {
      if [ "$1" = "-v" ] && [ "$2" = "flutter" ]; then return 1; fi
      builtin command "$@"
    }
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    # Git deployments build inside the project's own repo, which git falls back to
    # when the SDK's .git is broken.
    init_repo "$tmp"
    mkdir -p "$tmp/node_modules/.cache/flutter-0.0.0"
    script_path="$PWD/scripts/vercel-build.sh"
    cd "$tmp"
    VERCEL=1 VERCEL_ENV=production source "$script_path"
    echo "PUB_CACHE=$PUB_CACHE"
    echo "FLUTTER_HOME=$FLUTTER_HOME"
    test ! -d "$tmp/node_modules/.cache/flutter-0.0.0"
    test -f "$FLUTTER_HOME/.flutter-git.tar"

    # Simulate Vercel leaving an empty .git directory in the build cache on the next deploy.
    rm -rf "$FLUTTER_HOME/.git"
    mkdir -p "$FLUTTER_HOME/.git"
    unset FLUTTER_HOME
    VERCEL=1 VERCEL_ENV=production source "$script_path"
    test -f "$FLUTTER_HOME/.git/HEAD"
  `], {
    encoding: 'utf8',
    env: {
      ...process.env,
      PUB_CACHE: '',
      FLUTTER_HOME: '',
    },
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /PUB_CACHE=.*node_modules\/\.cache\/pub-cache/);
  assert.match(result.stdout, /FLUTTER_HOME=.*node_modules\/\.cache\/flutter-3\.50\.4/);
  assert.match(result.stdout, /cached-flutter pub get --enforce-lockfile/);
  assert.match(result.stdout, /cached-flutter build web --release --no-pub/);
  assert.equal((result.stdout.match(/^git clone /gm) || []).length, 1);
});
