#!/bin/bash
# Builds build/Kilter.app.
#   ./build.sh            build the app
#   ./build.sh --run      build and launch it from build/
#   ./build.sh --install  build, copy to /Applications and launch
#
# Set SIGN_IDENTITY to choose a signing certificate by name, or SIGN_IDENTITY=- to force ad-hoc signing.
# Set ARCHS="arm64 x86_64" to build for both kinds of Mac; the default is the Mac you are on.
# tools/release.sh uses both to make the files for a GitHub release.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Kilter"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
ICON="$BUILD_DIR/AppIcon.icns"

echo "▸ Compiling…"
ARCH_FLAGS=()
for arch in ${ARCHS:-}; do ARCH_FLAGS+=(--arch "$arch"); done
# The ${a[@]+...} form keeps an empty array from being an error in the bash 3.2 that macOS ships.
swift build -c release --product "$APP_NAME" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/$APP_NAME"

mkdir -p "$BUILD_DIR"
if [[ ! -f "$ICON" || tools/make-icon.swift -nt "$ICON" ]]; then
    echo "▸ Drawing the icon…"
    ICONSET="$BUILD_DIR/AppIcon.iconset"
    rm -rf "$ICONSET" && mkdir -p "$ICONSET"
    swift tools/make-icon.swift "$BUILD_DIR/icon_1024.png"
    for s in 16 32 128 256 512; do
        sips -z $s $s "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
        sips -z $((s * 2)) $((s * 2)) "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$ICON"
fi

echo "▸ Assembling $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

# Signing: an Apple Development or Developer ID certificate if the keychain has one (the Accessibility
# permission then survives a rebuild), otherwise ad-hoc (the permission must be granted again after every rebuild).
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -m1 -oE '"(Apple Development|Developer ID Application)[^"]*"' | tr -d '"' || true)}"
if [[ -n "$IDENTITY" && "$IDENTITY" != "-" ]]; then
    # A Developer ID signature needs Apple's timestamp to be notarized.
    TIMESTAMP="--timestamp=none"
    [[ "$IDENTITY" == "Developer ID Application"* ]] && TIMESTAMP="--timestamp"
    codesign --force --options runtime "$TIMESTAMP" --sign "$IDENTITY" "$APP"
    echo "▸ Signed with a certificate from your keychain."
else
    codesign --force --sign - "$APP"
    echo "▸ Signed ad-hoc (no certificate). macOS will ask for the Accessibility permission again after each rebuild."
fi

echo "✓ Done: $APP"

case "${1:-}" in
    --install)
        DEST="/Applications"
        [[ -w "$DEST" ]] || DEST="$HOME/Applications"
        mkdir -p "$DEST"
        pkill -x "$APP_NAME" 2>/dev/null || true
        rm -rf "$DEST/$APP_NAME.app"
        cp -R "$APP" "$DEST/"
        echo "✓ Installed: $DEST/$APP_NAME.app"
        open "$DEST/$APP_NAME.app"
        ;;
    --run)
        pkill -x "$APP_NAME" 2>/dev/null || true
        open "$APP"
        ;;
esac
