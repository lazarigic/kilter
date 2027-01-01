#!/bin/bash
# Makes the files for a GitHub release in build/release/. It uploads nothing.
#
#   ./tools/release.sh
#
#   Kilter.zip          always the same name, so releases/latest/download/Kilter.zip keeps working
#   Kilter-<version>.zip  the same file with the version in its name
#   SHA256SUMS          checksums of both; install.sh checks Kilter.zip against it
#
# The version is CFBundleShortVersionString in Resources/Info.plist.
#
# Without any settings the app is signed ad-hoc. To sign and notarize it, set:
#   DEVELOPER_ID     name of the certificate, "Developer ID Application: Name (TEAMID)"
# and one of these two sets of notarization credentials:
#   NOTARY_PROFILE   a profile saved with `xcrun notarytool store-credentials`
#   NOTARY_KEY, NOTARY_KEY_ID, NOTARY_ISSUER
#                    an App Store Connect API key: path to the .p8 file, key ID, issuer ID
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Kilter"
APP="build/$APP_NAME.app"
OUT="build/release"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"

fail() { echo "✗ $*" >&2; exit 1; }

# Check the credentials before the build, not after it.
NOTARY_ARGS=()
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE")
elif [[ -n "${NOTARY_KEY:-}${NOTARY_KEY_ID:-}${NOTARY_ISSUER:-}" ]]; then
    [[ -n "${NOTARY_KEY:-}" && -n "${NOTARY_KEY_ID:-}" && -n "${NOTARY_ISSUER:-}" ]] \
        || fail "Set all three of NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER."
    NOTARY_ARGS=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
fi
if [[ -n "${DEVELOPER_ID:-}" ]]; then
    [[ "$DEVELOPER_ID" == "Developer ID Application"* ]] \
        || fail "DEVELOPER_ID must be the full name of a \"Developer ID Application\" certificate."
elif [[ ${#NOTARY_ARGS[@]} -gt 0 ]]; then
    fail "Notarization needs a Developer ID signature. Set DEVELOPER_ID as well."
fi

# Never pick up another certificate by chance: a release is signed with DEVELOPER_ID or ad-hoc.
export SIGN_IDENTITY="${DEVELOPER_ID:--}"

echo "▸ $APP_NAME $VERSION for Apple Silicon and Intel"
if ! ARCHS="arm64 x86_64" ./build.sh; then
    echo "▸ The universal build failed (it needs Xcode, not only the Command Line Tools)."
    echo "▸ Building for Apple Silicon only…"
    ARCHS="arm64" ./build.sh
fi
codesign --verify --deep --strict "$APP"
BUILT_ARCHS="$(lipo -archs "$APP/Contents/MacOS/$APP_NAME")"

rm -rf "$OUT"
mkdir -p "$OUT"
pack() { ditto -c -k --norsrc --noextattr --keepParent "$APP" "$1"; }

if [[ ${#NOTARY_ARGS[@]} -gt 0 ]]; then
    echo "▸ Notarizing (usually a few minutes)…"
    pack "$OUT/upload.zip"
    RESULT="$(xcrun notarytool submit "$OUT/upload.zip" "${NOTARY_ARGS[@]}" --wait 2>&1)" \
        || fail "notarytool failed: $RESULT"
    echo "$RESULT"
    grep -q "status: Accepted" <<<"$RESULT" \
        || fail "Apple did not accept the app. See: xcrun notarytool log <submission id>"
    rm "$OUT/upload.zip"
    # Attach the ticket, so that the app opens on a Mac that is offline too.
    xcrun stapler staple "$APP"
    SIGNING="Developer ID, notarized"
elif [[ -n "${DEVELOPER_ID:-}" ]]; then
    SIGNING="Developer ID, NOT notarized (Gatekeeper still stops a browser download)"
else
    SIGNING="ad-hoc, not notarized (Gatekeeper stops a browser download)"
fi

pack "$OUT/$APP_NAME.zip"
cp "$OUT/$APP_NAME.zip" "$OUT/$APP_NAME-$VERSION.zip"
(cd "$OUT" && shasum -a 256 "$APP_NAME.zip" "$APP_NAME-$VERSION.zip" > SHA256SUMS)

echo
echo "✓ $OUT"
echo "  Version        $VERSION"
echo "  Architectures  $BUILT_ARCHS"
echo "  Signing        $SIGNING"
sed 's/^/  /' "$OUT/SHA256SUMS"
