# Building, signing and releasing Kilter

For installing the app, see the [README](../README.md#install). This page is for people who build it.

## Build it

You need macOS 13 or later and Swift 5.10 or later, which comes with Xcode or with the Command Line
Tools (`xcode-select --install`).

```bash
./build.sh             # build build/Kilter.app and stop
./build.sh --run       # build and launch from the build folder, without installing
./build.sh --install   # build, copy to /Applications and launch
swift test             # run the tests for the layout logic
```

`--install` uses `~/Applications` if your account cannot write to `/Applications`, and prints where the
app went. The build is for the Mac you are on. Set `ARCHS="arm64 x86_64"` to build for both kinds of Mac.

## Keep the Accessibility permission across rebuilds

Without a certificate, `build.sh` signs the app "ad-hoc". macOS then ties the Accessibility permission
to that exact build, so after every rebuild the Kilter switch in the list can look on while the new
build has no access. Reset the entry and open Kilter again:

```bash
tccutil reset Accessibility com.lazarigic.Kilter
```

To avoid this, sign with a certificate. Sign in to Xcode with your Apple ID (free) and let it create an
Apple Development certificate. `build.sh` finds it in your keychain and uses it, and the permission
stays in place. To choose a certificate yourself, run `SIGN_IDENTITY="its name" ./build.sh`.

A build signed this way is for your own Macs. It does not get past Gatekeeper on somebody else's.

## Make a release

1. Set the new version in `Resources/Info.plist`: `CFBundleShortVersionString`, and add one to
   `CFBundleVersion`.
2. Run `swift test`, then:

   ```bash
   ./tools/release.sh
   ```

   It builds the app for Apple Silicon and Intel and writes three files to `build/release/`:

   | File | What it is for |
   |---|---|
   | `Kilter.zip` | The name never changes, so `releases/latest/download/Kilter.zip` always works |
   | `Kilter-<version>.zip` | The same file with the version in its name |
   | `SHA256SUMS` | Checksums. `install.sh` checks the download against them |

   A universal build needs Xcode. With only the Command Line Tools the script may fall back to Apple
   Silicon, and it says so in its summary.

3. Try the installer on these files, in a folder of its own:

   ```bash
   KILTER_BASE_URL="file://$PWD/build/release" KILTER_INSTALL_DIR="$(mktemp -d)" KILTER_NO_OPEN=1 ./install.sh
   ```

4. Commit, push, and publish all three files under the tag `v<version>`:

   ```bash
   gh release create v1.0.0 build/release/* --title "Kilter 1.0.0" --generate-notes
   ```

The checksum protects against a damaged download. It comes from the same place as the app, so it does
not prove who made it. Only a Developer ID signature does that.

## Sign with a Developer ID and notarize

This needs a membership in the Apple Developer Program ($99 a year). With it a downloaded Kilter opens
without the detour through System Settings, and the Accessibility permission survives updates.

Save the notarization credentials in your keychain once:

```bash
xcrun notarytool store-credentials kilter
```

Then make the release with them:

```bash
DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=kilter ./tools/release.sh
```

In place of a saved profile you can use an App Store Connect API key: set `NOTARY_KEY` (path to the
`.p8` file), `NOTARY_KEY_ID` and `NOTARY_ISSUER`. Without these variables the release is signed ad-hoc.

When the first notarized release is out, update the Install section of the README: the steps for
"Open Anyway" and for granting the permission again after an update are then no longer needed.
