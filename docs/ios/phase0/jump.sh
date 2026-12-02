#!/usr/bin/env bash
# jump.sh MMDDhhmm: move the emulator clock with the screen off, so KEPT's gap detector
# sees Doze rather than "screen on while the lock was down".
A="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"; D="$(dirname "$0")"
"$A" shell input keyevent HOME; sleep 1; "$A" shell input keyevent SLEEP; sleep 2
"$D/settime.sh" "$1"; sleep 8
"$A" shell input keyevent WAKEUP; sleep 1; "$A" shell input keyevent 82; sleep 2
