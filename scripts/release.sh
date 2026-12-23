#!/usr/bin/env bash
# End-to-end release: build, sign, notarize, staple, package.
# Output: dist/VoiceSnippet.app.tar.gz and dist/VoiceSnippet.app.zip, ready to upload.
set -euo pipefail

cd "$(dirname "$0")/.."

./scripts/make-app.sh
./scripts/notarize.sh

echo "==> packaging tarball"
tar --uid 0 --gid 0 --uname root --gname wheel -czf dist/VoiceSnippet.app.tar.gz -C dist VoiceSnippet.app

echo "==> packaging zip"
ditto -c -k --keepParent dist/VoiceSnippet.app dist/VoiceSnippet.app.zip

echo "==> done: dist/VoiceSnippet.app.tar.gz"
ls -lh dist/VoiceSnippet.app.tar.gz
