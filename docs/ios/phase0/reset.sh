#!/usr/bin/env bash
# Clear KEPT, re-grant the special permissions, launch (pass "seed" for the seeded state).
A="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"; P=com.zenai.kept
"$A" shell pm clear $P >/dev/null
"$A" shell appops set $P GET_USAGE_STATS allow
"$A" shell appops set $P SYSTEM_ALERT_WINDOW allow
"$A" shell pm grant $P android.permission.POST_NOTIFICATIONS
"$A" shell pm grant $P android.permission.CAMERA 2>/dev/null
"$A" shell dumpsys deviceidle whitelist +$P >/dev/null
if [ "${1:-}" = seed ]; then "$A" shell am start -W -n $P/com.example.kept.MainActivity --ez seed true >/dev/null
else "$A" shell am start -W -n $P/com.example.kept.MainActivity >/dev/null; fi
