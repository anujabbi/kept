#!/usr/bin/env bash
# Builds the app and runs it on a connected iPhone.
#
#   scripts/run-device.sh [-fresh] [launch arguments…]
#
# The iPhone must be plugged in, unlocked, trusted by this Mac, with Developer Mode on
# (Settings → Privacy & Security → Developer Mode). Signing needs APPLE_TEAM_ID in the repo's .env
# and the Apple ID signed in to Xcode.
#
# -fresh deletes the installed app first (a clean store, onboarding from the start; Screen Time
# access has to be given again). Launch arguments a debug build understands: -seed (demo data, skips
# onboarding), -lockFrom N and -due N (minutes of day; 14:05 is 845).
# KEPT_DEVICE picks the iPhone by name or identifier (default: the one that is connected).
set -euo pipefail
cd "$(dirname "$0")/.."
FRESH=0
if [ "${1:-}" = "-fresh" ]; then FRESH=1; shift; fi

DEVICE="${KEPT_DEVICE:-}"
if [ -z "$DEVICE" ]; then
  LIST="$(mktemp -t kept-devices)"
  xcrun devicectl list devices --json-output "$LIST" >/dev/null
  FOUND="$(python3 - "$LIST" <<'EOF'
import json, sys
for device in json.load(open(sys.argv[1]))["result"]["devices"]:
    hardware = device.get("hardwareProperties", {})
    connection = device.get("connectionProperties", {})
    if (hardware.get("reality") == "physical" and hardware.get("platform") == "iOS"
            and connection.get("tunnelState") != "unavailable"):
        print(hardware["udid"])
EOF
)"
  rm -f "$LIST"
  case "$(printf '%s' "$FOUND" | grep -c .)" in
    0) echo "No iPhone found. Plug it in, unlock it and tap Trust; then try again."; exit 1 ;;
    1) DEVICE="$FOUND" ;;
    *) echo "More than one iPhone is connected. Name one: KEPT_DEVICE='My iPhone' $0"; exit 1 ;;
  esac
fi

xcodegen generate >/dev/null
LOG="$(mktemp -t kept-build)"
xcodebuild build -project KEPT.xcodeproj -scheme KEPT -configuration Debug \
  -destination "id=$DEVICE" -derivedDataPath DerivedData -allowProvisioningUpdates > "$LOG" 2>&1 || {
    grep -E "error:" "$LOG" | sort -u | head -40; echo "build failed: $LOG"; exit 1; }
if [ "$FRESH" = 1 ]; then
  xcrun devicectl device uninstall app --device "$DEVICE" com.zenai.kept.ios >/dev/null 2>&1 || true
fi
xcrun devicectl device install app --device "$DEVICE" \
  DerivedData/Build/Products/Debug-iphoneos/KEPT.app >/dev/null
xcrun devicectl device process launch --terminate-existing --device "$DEVICE" \
  com.zenai.kept.ios "$@" >/dev/null
echo "KEPT is running on the iPhone."
