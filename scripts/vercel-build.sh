#!/usr/bin/env bash
set -euo pipefail

# Neon injects the isolated branch connection before a Preview build starts.
# Stop the build if its schema cannot be updated.
if [ "${VERCEL_ENV:-development}" = "preview" ]; then
  npm run db:migrate:votes
  npm run db:migrate:seats
fi

# Vercel preserves node_modules between builds, not $HOME. Keep the pinned SDK
# and pub cache inside node_modules/.cache so subsequent builds reuse them.
if [ -n "${VERCEL:-}" ]; then
  VERCEL_CACHE_DIR="$PWD/node_modules/.cache"
  export PUB_CACHE="${PUB_CACHE:-$VERCEL_CACHE_DIR/pub-cache}"
fi

if ! command -v flutter >/dev/null 2>&1; then
  # Pinned so a new stable release cannot break an unrelated deployment.
  FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.4}"
  if [ -n "${VERCEL:-}" ]; then
    FLUTTER_HOME="${FLUTTER_HOME:-$VERCEL_CACHE_DIR/flutter-$FLUTTER_VERSION}"
  else
    FLUTTER_HOME="${FLUTTER_HOME:-$HOME/flutter}"
  fi

  if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
    if [ -n "${VERCEL:-}" ] && [ "$FLUTTER_HOME" = "$VERCEL_CACHE_DIR/flutter-$FLUTTER_VERSION" ]; then
      mkdir -p "$VERCEL_CACHE_DIR"
      rm -rf "$VERCEL_CACHE_DIR"/flutter-*
    else
      rm -rf "$FLUTTER_HOME"
    fi
    git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_HOME"
  fi

  export PATH="$FLUTTER_HOME/bin:$PATH"
fi

flutter config --enable-web
flutter pub get --enforce-lockfile

APP_ENV="${VERCEL_ENV:-development}"
BUILD_MODE="release"
if [ "$APP_ENV" = "preview" ]; then
  APP_ENV="development"
  BUILD_MODE="debug"
fi

# Flutter web downloads every registered font before the first frame. Ship the
# subsets from scripts/generate-web-fonts.py; native builds keep the full fonts.
if [ -n "${VERCEL:-}" ]; then
  cp assets/fonts/web/Pretendard-*.otf assets/fonts/
fi

flutter build web "--$BUILD_MODE" --no-pub --wasm --web-content-hash --base-href / \
  --dart-define=APP_ENV="$APP_ENV" \
  --dart-define=VERCEL_ENV="${VERCEL_ENV:-development}" \
  --dart-define=VERCEL_TARGET_ENV="${VERCEL_TARGET_ENV:-$APP_ENV}"

node scripts/optimize-web-build.js
