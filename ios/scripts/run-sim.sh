#!/usr/bin/env bash
# Builds the app and runs it in a booted Simulator.
#
#   scripts/run-sim.sh [-fresh] [launch arguments…]
#
# -fresh deletes the installed app first (a clean store, onboarding from the start). Launch
# arguments a debug build understands: -seed (demo data, skips onboarding), -lockFrom N and -due N
# (minutes of day), -screenTimeGranted (pretend Screen Time access was given; the Simulator has none).
# KEPT_SIM picks the simulator by name or UDID (default: the booted one).
set -euo pipefail
cd "$(dirname "$0")/.."
SIM="${KEPT_SIM:-booted}"
FRESH=0
if [ "${1:-}" = "-fresh" ]; then FRESH=1; shift; fi
xcodegen generate >/dev/null
LOG="$(mktemp -t kept-build)"
xcodebuild build -project KEPT.xcodeproj -scheme KEPT -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData > "$LOG" 2>&1 || {
    grep -E "error:" "$LOG" | sort -u | head -40; echo "build failed: $LOG"; exit 1; }
xcrun simctl terminate "$SIM" com.zenai.kept.ios 2>/dev/null || true
if [ "$FRESH" = 1 ]; then xcrun simctl uninstall "$SIM" com.zenai.kept.ios 2>/dev/null || true; fi
xcrun simctl install "$SIM" DerivedData/Build/Products/Debug-iphonesimulator/KEPT.app
xcrun simctl launch "$SIM" com.zenai.kept.ios "$@"
