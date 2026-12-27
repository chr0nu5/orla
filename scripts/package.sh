#!/bin/bash
# Rebuild, archive, then verify the app a user will actually extract.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
cd dist
ditto -c -k --keepParent --norsrc --noextattr Orla.app Orla.zip
shasum -a 256 Orla.zip > Orla.zip.sha256
shasum -a 256 -c Orla.zip.sha256
check="$(mktemp -d)"
trap 'rm -rf "$check"' EXIT
ditto -x -k Orla.zip "$check"
codesign --verify --strict --all-architectures "$check/Orla.app"
for arch in arm64 x86_64; do
    xcrun lipo "$check/Orla.app/Contents/MacOS/Orla" -verify_arch "$arch"
done
echo "Verified dist/Orla.zip and dist/Orla.zip.sha256"
