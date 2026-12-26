#!/usr/bin/env bash
set -euo pipefail

# Vercel ignoreCommand: exit 0 to skip the build, non-zero to proceed.
prev="${VERCEL_GIT_PREVIOUS_SHA:-}"
if [ -z "$prev" ] || ! git cat-file -e "${prev}^{commit}" 2>/dev/null; then
  exit 1
fi

git diff --quiet "$prev" HEAD -- \
  api assets lib migrations scripts server web \
  pubspec.yaml pubspec.lock package.json package-lock.json vercel.json
