#!/bin/bash
# Installs the latest release of Kilter, or updates it. Needs no Xcode and no sudo.
#
#   curl -fsSL https://raw.githubusercontent.com/lazarigic/kilter/main/install.sh | bash
#
# It downloads Kilter.zip from the latest GitHub release, checks it against the release's SHA-256
# checksum, puts Kilter.app in /Applications (or in ~/Applications if you cannot write there) and
# opens it. It changes no macOS settings.
#
# Options, as environment variables:
#   KILTER_INSTALL_DIR   install into this folder instead
#   KILTER_BASE_URL      download from here instead (a file:// URL works, for testing)
#   KILTER_NO_OPEN=1     do not open the app at the end
set -euo pipefail

APP_NAME="Kilter"
BUNDLE_ID="com.lazarigic.Kilter"
BASE_URL="${KILTER_BASE_URL:-https://github.com/lazarigic/kilter/releases/latest/download}"
TMP=""

say() { echo "▸ $*"; }
fail() { echo "✗ $*" >&2; exit 1; }
cleanup() { if [[ -n "$TMP" ]]; then rm -rf "$TMP"; fi; }

# Everything is in a function that runs on the last line, so a download of this script that is cut
# short does nothing.
main() {
    [[ "$(uname -s)" == "Darwin" ]] || fail "$APP_NAME is a macOS app."
    local macos
    macos="$(sw_vers -productVersion)"
    [[ "${macos%%.*}" -ge 13 ]] || fail "$APP_NAME needs macOS 13 or later. This Mac has $macos."

    TMP="$(mktemp -d)"
    trap cleanup EXIT

    say "Downloading the latest release…"
    curl -fsSL --retry 2 -o "$TMP/$APP_NAME.zip" "$BASE_URL/$APP_NAME.zip" \
        || fail "Could not download $BASE_URL/$APP_NAME.zip"
    curl -fsSL --retry 2 -o "$TMP/SHA256SUMS" "$BASE_URL/SHA256SUMS" \
        || fail "Could not download $BASE_URL/SHA256SUMS"

    say "Checking the checksum…"
    local expected actual
    expected="$(awk -v f="$APP_NAME.zip" '$2 == f { print $1 }' "$TMP/SHA256SUMS")"
    actual="$(shasum -a 256 "$TMP/$APP_NAME.zip" | awk '{ print $1 }')"
    [[ -n "$expected" ]] || fail "The release has no checksum for $APP_NAME.zip. Nothing was installed."
    [[ "$expected" == "$actual" ]] \
        || fail "The checksum does not match, so the download is damaged or incomplete. Nothing was installed."

    local new="$TMP/unpacked/$APP_NAME.app"
    ditto -x -k "$TMP/$APP_NAME.zip" "$TMP/unpacked"
    [[ -d "$new" ]] || fail "$APP_NAME.app is not in the download. Nothing was installed."
    codesign --verify --deep --strict "$new" 2>/dev/null \
        || fail "The signature of the app is broken. Nothing was installed."
    [[ "$(defaults read "$new/Contents/Info" CFBundleIdentifier)" == "$BUNDLE_ID" ]] \
        || fail "The download is not $APP_NAME. Nothing was installed."
    check_architecture "$new"

    local dest="${KILTER_INSTALL_DIR:-}"
    if [[ -z "$dest" ]]; then
        dest="/Applications"
        [[ -w "$dest" ]] || dest="$HOME/Applications"
    fi
    mkdir -p "$dest"
    local app="$dest/$APP_NAME.app" updating=""
    if [[ -e "$app" ]]; then updating=1; fi

    # Copy next to the old app first, then swap, so a failed copy never leaves you without one.
    local staged="$dest/.$APP_NAME.new.$$"
    if ! ditto "$new" "$staged"; then
        rm -rf "$staged"
        fail "Could not write to $dest."
    fi
    if [[ -n "$updating" ]]; then
        mv "$app" "$TMP/old.app" || { rm -rf "$staged"; fail "Could not replace $app. Move it to the Trash in Finder and run this again."; }
    fi
    if ! mv "$staged" "$app"; then
        if [[ -n "$updating" ]]; then mv "$TMP/old.app" "$app"; fi
        rm -rf "$staged"
        fail "Could not install to $app."
    fi

    local version
    version="$(defaults read "$app/Contents/Info" CFBundleShortVersionString)"
    echo "✓ $APP_NAME $version is in $dest"
    next_steps "$app" "$updating"

    if [[ -z "${KILTER_NO_OPEN:-}" ]]; then
        # Quit a running copy, so that the new one starts.
        if pkill -x "$APP_NAME" 2>/dev/null; then sleep 1; fi
        open "$app" || say "Open $app yourself to start it."
    fi
}

# Stops early if the release was built for Apple Silicon only and this is an Intel Mac.
# `lipo` belongs to the developer tools, so this reads the output of `file`, which every Mac has.
check_architecture() {
    local machine
    machine="$(uname -m)"
    [[ "$(file "$1/Contents/MacOS/$APP_NAME")" == *"$machine"* ]] \
        || fail "This release does not support $machine Macs. Nothing was installed."
}

next_steps() {
    local app="$1" updating="$2" signature
    signature="$(codesign -dv "$app" 2>&1 || true)"
    echo
    if [[ -n "$updating" && "$signature" == *"Signature=adhoc"* ]]; then
        cat <<TEXT
This was an update, so macOS has to be told again that $APP_NAME may move windows (its permission is
tied to the exact build). If shortcuts do nothing, run this and open $APP_NAME again:

  tccutil reset Accessibility $BUNDLE_ID

Then turn on $APP_NAME in System Settings > Privacy & Security > Accessibility.
TEXT
    else
        cat <<TEXT
Last step: turn on $APP_NAME in System Settings > Privacy & Security > Accessibility.
macOS needs that before an app may move windows. $APP_NAME asks for it when it opens.
TEXT
    fi
    echo
}

main "$@"
