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

# Compiles the icon and accent colour. Cay.icon opens in Icon Composer. This makes the glass, dark and tinted versions.
xcrun actool Support/Cay.icon Support/Assets.xcassets --compile "$app/Contents/Resources" --app-icon Cay --accent-color AccentColor \
    --platform macosx --minimum-deployment-target 27.0 --errors --warnings \
    --output-partial-info-plist build/icon.plist --output-format human-readable-text

# Uses a development certificate if there is one, otherwise ad-hoc signing ("-").
identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}' || true)}"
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
