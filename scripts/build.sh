#!/bin/bash
# Build a single app that runs on both Apple silicon and Intel Macs.
set -euo pipefail
cd "$(dirname "$0")/.."

config=(--arch arm64 --arch x86_64 --configuration release)
swift build "${config[@]}" --product Orla
bin="$(swift build "${config[@]}" --show-bin-path)"
app="dist/Orla.app"
icons=".build/Orla.iconset"
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"

swiftc Sources/Orla/Horizon.swift scripts/Icon.swift -o .build/orla-icon
.build/orla-icon "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/Orla.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
install -m 755 "$bin/Orla" "$app/Contents/MacOS/Orla"
plutil -lint "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
    xcrun lipo -verify_arch "$arch" "$app/Contents/MacOS/Orla"
done
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures --verbose "$app"
echo "Built $app"
