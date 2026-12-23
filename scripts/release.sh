#!/usr/bin/env bash
# End-to-end release: build, sign, check for private paths, notarize, staple, package.
# Output: dist/VoiceSnippet.app.tar.gz and dist/VoiceSnippet.app.zip, ready to upload.
#
# Swift embeds source paths in the binary, so this builds in a neutral folder
# instead of your home folder.
set -euo pipefail

cd "$(dirname "$0")/.."
REPO="$PWD"
BUILD="/Users/Shared/voice-snippet-build"

mkdir -p "$BUILD"
rsync -a --delete --exclude .git --exclude .build --exclude dist "$REPO/" "$BUILD/"
cd "$BUILD"
./scripts/make-app.sh

echo "==> checking for the builder's home folder"
if LC_ALL=C grep -raqF "$HOME" dist/VoiceSnippet.app; then
    echo "error: the app contains $HOME. Not releasing." >&2
    exit 1
fi

./scripts/notarize.sh

mkdir -p "$REPO/dist"
echo "==> packaging"
tar --uid 0 --gid 0 --uname root --gname wheel -czf "$REPO/dist/VoiceSnippet.app.tar.gz" -C dist VoiceSnippet.app
ditto -c -k --keepParent dist/VoiceSnippet.app "$REPO/dist/VoiceSnippet.app.zip"

echo "==> done:"
ls -lh "$REPO"/dist/VoiceSnippet.app.*
