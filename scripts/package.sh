#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Part of Clearsill.
#
# Builds Clearsill for one processor type and packages it as a disk image.
# Usage: scripts/package.sh arm64|x86_64
#
# Each architecture has its own build folder, so both can be built at once.
set -euo pipefail
cd "$(dirname "$0")/.."

arch="${1:-}"
case "$arch" in
    arm64) label="Apple-Silicon" ;;
    x86_64) label="Intel" ;;
    *) echo "Usage: $0 arm64|x86_64" >&2; exit 64 ;;
esac

version="$(cat VERSION)"
scratch=".build/release-$arch"
stage="build/$arch"
app="$stage/Clearsill.app"
# The name has no version, so that a link to the latest release always works.
image="dist/Clearsill-$label.dmg"

swift build -c release --arch "$arch" --scratch-path "$scratch"
products="$(swift build -c release --arch "$arch" --scratch-path "$scratch" --show-bin-path)"

# Assemble the bundle. The licences travel with the app, as they require.
rm -rf "$stage"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Helpers" dist
cp "$products/Clearsill" "$app/Contents/MacOS/Clearsill"
cp "$products/clearsill-cli" "$app/Contents/Helpers/clearsill-cli"
# SwiftPM records the deployment target as the SDK version. macOS reads that value
# to decide whether an app gets the current design, so without this correction the
# sidebar and toolbar would not use Liquid Glass.
sdk="$(xcrun --sdk macosx --show-sdk-version)"
for binary in "$app/Contents/MacOS/Clearsill" "$app/Contents/Helpers/clearsill-cli"; do
    vtool -set-build-version macos 14.0 "$sdk" -replace -output "$binary.new" "$binary" 2>/dev/null
    chmod 755 "$binary.new"
    mv "$binary.new" "$binary"
done
sed "s/@VERSION@/$version/g" Resources/Info.plist > "$app/Contents/Info.plist"
cp Resources/AppIcon.icns LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
cp -R LICENSES "$app/Contents/Resources/"

# Set SIGN_IDENTITY to a Developer ID to produce a build that can be notarized.
# The default is an ad-hoc signature, which identifies nobody.
identity="${SIGN_IDENTITY:--}"
codesign --force --options runtime --sign "$identity" "$app/Contents/Helpers/clearsill-cli"
codesign --force --options runtime --sign "$identity" "$app"
codesign --verify --strict --deep "$app"

# Check that the result has the right SDK version and processor type.
vtool -show-build "$app/Contents/MacOS/Clearsill" | grep -q "sdk $sdk"
[ "$(lipo -archs "$app/Contents/MacOS/Clearsill")" = "$arch" ]

ln -s /Applications "$stage/Applications"
rm -f "$image"
hdiutil create -quiet -volname "Clearsill" -srcfolder "$stage" -format UDZO "$image"
echo "Created $image"
