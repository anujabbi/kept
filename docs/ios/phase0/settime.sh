#!/usr/bin/env bash
# settime.sh MMDDhhmm [YYYY]  set the emulator clock (needs adb root); "auto" restores network time.
A="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
if [ "$1" = auto ]; then "$A" shell settings put global auto_time 1; exit; fi
"$A" root >/dev/null; "$A" shell settings put global auto_time 0
"$A" shell "date $1${2:-2026}.00" && "$A" shell am broadcast -a android.intent.action.TIME_SET >/dev/null
