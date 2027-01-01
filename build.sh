#!/bin/bash
# Builds LangKeys. Everything but --release makes "LangKeys Staging": its own name, red-striped
# icon, identifier and settings, so it never gets mixed up with the real app or replaces it.
#   (no flag)   build/LangKeys Staging.app
#   --install   also copy it into /Applications and launch it
#   --dmg       also package it as build/LangKeys-Staging-<version>.dmg (local use only)
#   --release   LangKeys itself: Developer ID sign + notarize + staple, ready to hand out
set -euo pipefail

cd "$(dirname "$0")"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
MODE="${1:-}"
if [[ "$MODE" == "--release" ]]; then
  NAME="LangKeys"
else
  NAME="LangKeys Staging"
fi
APP="build/$NAME.app"

# A universal build is driven by Xcode's build system, so it needs full Xcode selected, not
# just the Command Line Tools. Asking xcodebuild is the test that keeps working: probing for
# xcbuild inside XCBuild.framework used to answer this, but recent Xcode no longer ships that
# binary, and the check then quietly downgraded every build to a single architecture.
if xcodebuild -version >/dev/null 2>&1; then
  UNIVERSAL=1
  echo "==> Building (universal release)"
  swift build -c release --arch arm64 --arch x86_64
  # Ask where it went: Xcode 27 moved it, and the old folder keeps an old binary that a fixed
  # path would go on packaging.
  BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/LangKeys"
else
  # No xcbuild, so no universal binary — build for whichever arch this machine runs and
  # let SwiftPM report the output path, which differs from the Xcode build system's.
  UNIVERSAL=0
  ARCH="$(uname -m)"
  echo "==> Building (release, $ARCH only — universal needs full Xcode, not just the CLT)"
  swift build -c release --arch "$ARCH"
  BIN="$(swift build -c release --arch "$ARCH" --show-bin-path)/LangKeys"
fi

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/LangKeys"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ "$MODE" != "--release" ]]; then
  cp Resources/AppIcon-Staging.icns "$APP/Contents/Resources/AppIcon.icns"
  # A plus after the commit means there were changes on top of it.
  COMMIT="$(git rev-parse --short HEAD)$([[ -z "$(git status --porcelain)" ]] || echo +)"
  /usr/libexec/PlistBuddy \
    -c "Set :CFBundleIdentifier so.dou.langkeys.staging" \
    -c "Set :CFBundleName $NAME" -c "Set :CFBundleDisplayName $NAME" \
    -c "Set :CFBundleShortVersionString $VERSION-staging" \
    -c "Add :LangKeysCommit string $COMMIT" "$APP/Contents/Info.plist"
fi
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
# The dictation pipeline is FluidAudio's, and its license asks to come along.
cp Sources/CohereASR/LICENSE "$APP/Contents/Resources/FluidAudio-LICENSE.txt"

make_dmg() {
  local dmg="$1" stage="build/dmg"
  rm -rf "$stage" "$dmg"
  mkdir -p "$stage"
  cp -R "$APP" "$stage/$NAME.app"
  # The Applications symlink is what makes the window a drag-to-install target.
  ln -s /Applications "$stage/Applications"
  hdiutil create -volname "$NAME" -srcfolder "$stage" -ov -format UDZO "$dmg" >/dev/null
  rm -rf "$stage"
}

if [[ "$MODE" == "--release" ]]; then
  if [[ "$UNIVERSAL" == 0 ]]; then
    echo "⚠️  This build is $(uname -m) only, so the DMG won't run on other Macs."
    echo "    Install Xcode and 'sudo xcode-select -s /Applications/Xcode.app' for a universal build."
  fi
  [[ -f .env ]] || { echo "❌ .env missing (see .env.example)"; exit 1; }
  set -a; source .env; set +a
  : "${APPLE_API_KEY:?not set in .env}" "${APPLE_API_KEY_ID:?not set in .env}"
  : "${APPLE_API_ISSUER:?not set in .env}" "${APPLE_TEAM_ID:?not set in .env}"

  # Pick the Developer ID cert by hash so a keychain with several identities is unambiguous.
  # The `|| true` matters: with `set -e` and pipefail, grep finding nothing would abort the
  # script right here, with no output at all, instead of reaching the message below.
  IDENTITY="$(security find-identity -v -p codesigning \
    | grep "Developer ID Application" | grep "$APPLE_TEAM_ID" | head -1 | awk '{print $2}' \
    || true)"
  [[ -n "$IDENTITY" ]] || {
    echo "❌ No 'Developer ID Application' certificate for team $APPLE_TEAM_ID in the keychain."
    echo "   Note that an 'Apple Distribution' certificate is a different thing and cannot be"
    echo "   used for notarized, directly distributed builds. Identities available:"
    security find-identity -v -p codesigning | sed 's/^/   /'
    exit 1
  }

  # APPLE_API_KEY may be a path to the .p8 or the key itself; notarytool needs a file.
  KEY_FILE=""
  CLEANUP_KEY=0
  if [[ -f "$APPLE_API_KEY" ]]; then
    KEY_FILE="$APPLE_API_KEY"
  else
    KEY_FILE="$(mktemp -t langkeys-key).p8"
    CLEANUP_KEY=1
    umask 077
    printf '%s\n' "$APPLE_API_KEY" > "$KEY_FILE"
  fi
  # This has to end on a success: a `[[ ... ]] && rm` that short-circuits leaves the trap
  # failing, and a failing EXIT trap overrides the script's own exit 0 — a fully successful
  # release then reports failure, which is exactly what it did in CI.
  cleanup() {
    if [[ "$CLEANUP_KEY" == 1 ]]; then rm -f "$KEY_FILE"; fi
    return 0
  }
  trap cleanup EXIT

  echo "==> Signing with Developer ID (hardened runtime)"
  # Under the hardened runtime the microphone stays silent without its entitlement.
  codesign --force --options runtime --timestamp \
    --entitlements Resources/LangKeys.entitlements \
    --identifier so.dou.langkeys --sign "$IDENTITY" "$APP"
  codesign --verify --strict --verbose=2 "$APP"

  notarize() {
    xcrun notarytool submit "$1" \
      --key "$KEY_FILE" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER" --wait
  }

  # Two passes: the app is notarized and stapled first, so a copied-out app launches even
  # with no network. Stapling the DMG alone would not cover that.
  echo "==> Notarizing the app (uploads to Apple, takes a few minutes)"
  ditto -c -k --keepParent "$APP" build/LangKeys.zip
  notarize build/LangKeys.zip
  rm -f build/LangKeys.zip
  xcrun stapler staple "$APP"

  # The zip is what the in-app updater downloads: it unpacks with ditto and needs no
  # mounting, and it carries the stapled app made just above.
  ZIP="build/LangKeys-$VERSION.zip"
  echo "==> Packaging $ZIP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"

  DMG="build/LangKeys-$VERSION.dmg"
  echo "==> Packaging $DMG"
  make_dmg "$DMG"
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"

  echo "==> Notarizing the disk image"
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  spctl -a -t open --context context:primary-signature -v "$DMG"

  echo "==> Done: $DMG and $ZIP (signed, notarized, stapled)"
  exit 0
fi

# macOS ties the Accessibility grant to the certificate, so a build signed with one keeps it
# across rebuilds. Ad-hoc signed, every build counts as another app and has to be allowed again.
IDENTITY="${LANGKEYS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
  | grep "Apple Development" | head -1 | awk '{print $2}' || true)}"
if [[ -z "$IDENTITY" ]]; then
  echo "==> No Apple Development certificate: signing ad hoc, so macOS will ask for permissions again"
  IDENTITY="-"
fi
codesign --force --sign "$IDENTITY" --entitlements Resources/LangKeys.entitlements \
  --identifier so.dou.langkeys.staging "$APP"

if [[ "$MODE" == "--dmg" ]]; then
  DMG="build/LangKeys-Staging-$VERSION.dmg"
  echo "==> Packaging $DMG"
  make_dmg "$DMG"
  echo "==> Done: $DMG"
  echo "    Not notarized — use ./build.sh --release to make one others can open."
elif [[ "$MODE" == "--install" ]]; then
  echo "==> Installing to /Applications"
  pkill -x LangKeys || true
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" "/Applications/$NAME.app"
  open "/Applications/$NAME.app"
  echo "==> Running from /Applications"
else
  echo "==> Done: $APP"
  echo "    Run ./build.sh --install to install and launch it."
fi
