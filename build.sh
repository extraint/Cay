#!/bin/bash
# Builds Cay.app. Usage: ./build.sh [run|dmg]
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --product Cay
bin="$(swift build -c release --show-bin-path)/Cay"

app="build/Cay.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Cay"
cp Support/Info.plist "$app/Contents/Info.plist"

# The helper that sees what other apps and websites play. See ThirdParty/mediaremote-adapter.
helper="ThirdParty/mediaremote-adapter"
framework="$app/Contents/Frameworks/MediaRemoteAdapter.framework"
mkdir -p "$framework/Versions/A/Resources"
clang -dynamiclib -fobjc-arc -fvisibility=default -O2 -w -arch arm64 -mmacosx-version-min=27.0 \
    -I "$helper/include" -I "$helper/src" $(find "$helper/src" -name '*.m') \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
    -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter -o "$framework/Versions/A/MediaRemoteAdapter"
ln -s A "$framework/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$framework/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$framework/Resources"
plutil -create xml1 "$framework/Versions/A/Resources/Info.plist"
for pair in CFBundleIdentifier=com.vandenbe.MediaRemoteAdapter CFBundleExecutable=MediaRemoteAdapter CFBundleName=MediaRemoteAdapter \
    CFBundlePackageType=FMWK CFBundleShortVersionString=0.1 CFBundleVersion=0.1.0; do
    plutil -insert "${pair%%=*}" -string "${pair#*=}" "$framework/Versions/A/Resources/Info.plist"
done
cp "$helper/bin/mediaremote-adapter.pl" "$app/Contents/Resources/"
cp "$helper/LICENSE" "$app/Contents/Resources/mediaremote-adapter-LICENSE.txt"

# Compiles the icon and accent colour. Cay.icon opens in Icon Composer. This makes the glass, dark and tinted versions.
xcrun actool Support/Cay.icon Support/Assets.xcassets --compile "$app/Contents/Resources" --app-icon Cay --accent-color AccentColor \
    --platform macosx --minimum-deployment-target 27.0 --errors --warnings \
    --output-partial-info-plist build/icon.plist --output-format human-readable-text

# Uses a development certificate if there is one, otherwise ad-hoc signing ("-").
identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}' || true)}"
codesign --force --sign "${identity:--}" "$framework"
codesign --force --sign "${identity:--}" "$app"

echo "Built $app"

case "${1:-}" in
run)
    open "$app"
    ;;
dmg)
    # The usual installer window: the app next to a shortcut to Applications.
    staging="$(mktemp -d)"
    trap 'rm -rf "$staging"' EXIT
    cp -R "$app" "$staging/"
    ln -s /Applications "$staging/Applications"
    hdiutil create -volname Cay -srcfolder "$staging" -format UDZO -ov build/Cay.dmg
    hdiutil verify build/Cay.dmg
    echo "Built build/Cay.dmg"
    ;;
esac
