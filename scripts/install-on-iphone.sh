#!/bin/bash
# Builds Hardlock on this Mac and installs it on the iPhone plugged into it.
#
#   ./scripts/install-on-iphone.sh              (uses the Team ID saved in Local.xcconfig)
#   ./scripts/install-on-iphone.sh ABCDE12345   (saves that Team ID, then builds)
#
# Before the first run:
#   1. Install Xcode from the Mac App Store and open it once.
#   2. Xcode > Settings > Accounts: add the Apple Account that is in the paid Apple Developer Program.
#   3. Plug the iPhone in, unlock it and tap Trust.
set -euo pipefail
cd "$(dirname "$0")/.."

say() { printf '\n==> %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || die "This has to run on a Mac."
xcodebuild -version >/dev/null 2>&1 || die "Xcode isn't ready. Install it from the App Store, open it once, then run: sudo xcode-select -s /Applications/Xcode.app"

# --- Team ID -------------------------------------------------------------
if [ $# -ge 1 ]; then
  echo "DEVELOPMENT_TEAM = $1" > Local.xcconfig
fi
TEAM=""
if [ -f Local.xcconfig ]; then
  TEAM=$(sed -n 's/^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*\([A-Z0-9]*\).*/\1/p' Local.xcconfig | head -1)
fi
[ -n "$TEAM" ] || die "No Team ID yet. Find it at developer.apple.com/account under Membership details (10 letters and numbers), then run:  ./scripts/install-on-iphone.sh YOURTEAMID"

# --- Project -------------------------------------------------------------
if ! command -v xcodegen >/dev/null 2>&1; then
  command -v brew >/dev/null 2>&1 || die "XcodeGen is needed. Install Homebrew from brew.sh, then run this again."
  say "Installing XcodeGen"
  brew install xcodegen
fi
say "Generating the Xcode project"
xcodegen generate

# --- iPhone --------------------------------------------------------------
say "Looking for a connected iPhone"
DEST=$(xcodebuild -project Hardlock.xcodeproj -scheme Hardlock -showdestinations 2>/dev/null \
  | grep 'platform:iOS,' | grep -v -i -e placeholder -e simulator || true)
DEVICE=$(printf '%s\n' "$DEST" | sed -n 's/.*[{ ,]id:\([^,} ]*\).*/\1/p' | head -1)
[ -n "$DEVICE" ] || die "No iPhone found. Plug it in, unlock it, tap Trust, and check Settings > Privacy & Security > Developer Mode is on."
echo "Using iPhone $DEVICE"

# --- Build, sign, install -------------------------------------------------
say "Building and signing (the first run also registers the phone and app with Apple)"
xcodebuild build \
  -project Hardlock.xcodeproj \
  -scheme Hardlock \
  -configuration Debug \
  -destination "id=$DEVICE" \
  -derivedDataPath build \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  -quiet \
  || die "The build failed. The lines above say why. A message about 'Family Controls' and 'personal development teams' means the Apple Account isn't in the paid Developer Program."

APP="build/Build/Products/Debug-iphoneos/Hardlock.app"
[ -d "$APP" ] || die "Build finished but $APP is missing."

say "Installing on the iPhone"
xcrun devicectl device install app --device "$DEVICE" "$APP" \
  || die "Install failed. Keep the phone unlocked and make sure Developer Mode is on (Settings > Privacy & Security > Developer Mode)."

say "Done. Open Hardlock on the iPhone."
