#!/bin/bash
# Builds Hardlock on this Mac and installs it on the iPhone plugged into it.
#
#   ./scripts/install-on-iphone.sh              (uses the Team ID saved in Local.xcconfig)
#   ./scripts/install-on-iphone.sh ABCDE12345   (saves that Team ID, then builds)
#
# With more than one iPhone or iPad connected, pick one by its id:
#   HARDLOCK_DEVICE=00008110-0000000000000000 ./scripts/install-on-iphone.sh
#
# Before the first run:
#   1. Install Xcode, open it once, and let it install the iOS platform when it offers.
#   2. Xcode > Settings > Accounts: add the Apple Account that is in the paid Apple Developer Program.
#   3. Plug the iPhone (iOS 17 or later) in, unlock it and tap Trust.
set -euo pipefail
cd "$(dirname "$0")/.."

# Homebrew's folder isn't on the PATH of a fresh Terminal on Apple silicon Macs.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

say() { printf '\n==> %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || die "This has to run on a Mac."
xcodebuild -version >/dev/null 2>&1 || die "Xcode isn't ready. Install it from the App Store, open it once, then run: sudo xcode-select -s /Applications/Xcode.app"
xcrun --find devicectl >/dev/null 2>&1 || die "This needs Xcode 15 or later."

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
  command -v brew >/dev/null 2>&1 || die "XcodeGen is needed and Homebrew isn't installed. Install Homebrew from brew.sh, then run this again."
  say "Installing XcodeGen"
  brew install xcodegen
fi
say "Generating the Xcode project"
xcodegen generate

# --- iPhone --------------------------------------------------------------
say "Looking for a connected iPhone"
ALL=$(xcodebuild -project Hardlock.xcodeproj -scheme Hardlock -showdestinations 2>&1 || true)
physical() { grep 'platform:iOS,' | grep -v -i -e placeholder -e simulator || true; }
AVAILABLE=$(printf '%s\n' "$ALL" | awk '/Available destinations/{on=1;next} /Ineligible destinations/{on=0} on' | physical)
INELIGIBLE=$(printf '%s\n' "$ALL" | awk '/Ineligible destinations/{on=1;next} on' | physical)
id_of() { sed -n 's/.*[{ ,]id:\([^,} ]*\).*/\1/p'; }

if [ -n "${HARDLOCK_DEVICE:-}" ]; then
  DEVICE="$HARDLOCK_DEVICE"
else
  COUNT=$(printf '%s\n' "$AVAILABLE" | grep -c 'platform:iOS,' || true)
  if [ "$COUNT" -eq 0 ]; then
    if [ -n "$INELIGIBLE" ]; then
      echo "Xcode can see a device but can't use it yet:"
      printf '%s\n' "$INELIGIBLE"
    else
      printf '%s\n' "$ALL" | tail -15
    fi
    echo
    echo "What Xcode's device tool sees:"
    xcrun devicectl list devices 2>&1 | tail -10 || true
    die "No usable iPhone found. Plug it in, unlock it and tap Trust. Then pair it: in Xcode open Window > Devices and Simulators (Xcode 27: Open Developer Tool > Device Hub), select the phone and click Pair if shown. Then turn on Settings > Privacy & Security > Developer Mode on the phone and restart it. The phone needs iOS 17 or later."
  fi
  if [ "$COUNT" -gt 1 ]; then
    echo "More than one device is connected:"
    printf '%s\n' "$AVAILABLE"
    die "Unplug the others, or choose one:  HARDLOCK_DEVICE=<its id> ./scripts/install-on-iphone.sh"
  fi
  DEVICE=$(printf '%s\n' "$AVAILABLE" | id_of | head -1)
  echo "Using:$(printf '%s\n' "$AVAILABLE" | sed -n 's/.*name:\([^}]*\).*/ \1/p' | head -1)"
fi
[ -n "$DEVICE" ] || die "Couldn't read the iPhone's id from Xcode."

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
  || die "Install failed. Keep the phone unlocked, make sure it is on iOS 17 or later and that Developer Mode is on (Settings > Privacy & Security > Developer Mode)."

# --- How long this copy lasts ----------------------------------------------
expiry() { security cms -D -i "$1" 2>/dev/null | plutil -extract ExpirationDate raw -o - - 2>/dev/null || true; }
APP_EXPIRY=$(expiry "$APP/embedded.mobileprovision")
EXT_EXPIRY=$(expiry "$APP/PlugIns/HardlockMonitor.appex/embedded.mobileprovision")
epoch() { date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$1" +%s 2>/dev/null || true; }
A=$(epoch "$APP_EXPIRY"); E=$(epoch "$EXT_EXPIRY")
EARLIEST=""; LATEST=""
for T in $A $E; do
  if [ -z "$EARLIEST" ] || [ "$T" -lt "$EARLIEST" ]; then EARLIEST=$T; fi
  if [ -z "$LATEST" ] || [ "$T" -gt "$LATEST" ]; then LATEST=$T; fi
done
MARGIN=$((3 * 24 * 60 * 60))   # keep in step with BuildExpiry.retireMargin

if [ -n "$EARLIEST" ] && [ "$(date +%s)" -ge $((EARLIEST - MARGIN)) ]; then
  say "Installed, but this copy is already at the end of its life and will not block anything."
  echo "Run this script again after $(date -r "$LATEST") to get a copy that lasts another year."
else
  say "Done. Open Hardlock on the iPhone."
  if [ -n "$EARLIEST" ]; then
    echo "This copy stops blocking on $(date -r $((EARLIEST - MARGIN))) and stops opening on $(date -r "$EARLIEST")."
    echo "Running this script again only gives a later date after $(date -r "$LATEST")."
  fi
fi
