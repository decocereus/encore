#!/bin/sh
# Builds build/Encore.app using the native Blood compiler, pkg/ui, and Sparkle.
#
#   ./build.sh            # builds build/Encore.app (ad-hoc signed)
#   ./build.sh --install  # also copies it to /Applications
#
# Set SIGN_IDENTITY to sign with a Developer ID certificate (release.sh does this).
set -eu
cd "$(dirname "$0")"

INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

SPARKLE_VER=2.10.1
SPARKLE_DIR=.build/sparkle
if [ ! -d "$SPARKLE_DIR/Sparkle.framework" ]; then
  echo "==> Downloading Sparkle $SPARKLE_VER"
  mkdir -p "$SPARKLE_DIR"
  curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VER/Sparkle-$SPARKLE_VER.tar.xz" \
    | tar -xJ -C "$SPARKLE_DIR"
fi

APP=build/Encore.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

blood build --release encore.main -o "$APP/Contents/MacOS/Encore"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
ditto "$SPARKLE_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

IDENTITY="${SIGN_IDENTITY:--}"
# Hardened runtime and a timestamp are needed for notarization. An ad-hoc
# build cannot use the hardened runtime: library validation rejects Sparkle.
FLAGS="--options runtime --timestamp"
[ "$IDENTITY" = "-" ] && FLAGS=""
# shellcheck disable=SC2086
sign() { codesign --force $FLAGS --sign "$IDENTITY" "$@"; }
# Sign Sparkle's nested helpers from the inside out, then the app.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
sign "$SPARKLE/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
sign "$SPARKLE/Autoupdate"
sign "$SPARKLE/Updater.app"
sign "$APP/Contents/Frameworks/Sparkle.framework"
sign "$APP"

if [ "$INSTALL" = 1 ]; then
  rm -rf /Applications/Encore.app
  cp -R "$APP" /Applications/
  echo "Installed /Applications/Encore.app"
else
  echo "Built $APP"
fi
