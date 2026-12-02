# Phase 0 captures

Android reference for the iPhone port, taken on the `kept_api35` emulator from `main` @ 79bc543 (v2.2)
on 2026-12-01. Sign-off page: https://claude.ai/artifact/KZU9MBuYfnAWw8eQEFKduX (private to the owner).

- `shots/`: 88 screenshots, 1080×2400. Names group by screen (`onb*`, `home_*`, `lock_*`, `break_*`,
  `recap_*`, `moment_*`, `collection*`, `settings_*`, `promise*`, `history*`, `permissions_*`).
- `clips/`: 13 screen recordings of the animations. Not in git (45 MB); they live in this worktree and
  on the sign-off page.
- `k.py`: adb helper (list nodes, tap by text, screenshot, record). `reset.sh`: clear, grant, launch
  (`seed` for the seeded state). `build_page.py` + `page_head.html`: build the sign-off page.
  `sheet.swift`: contact sheet from a clip, to check a recording without a video player.

## Moving the emulator clock

Recap outcomes, the evolve moment and night lockdown need other days and hours. `settime.sh` sets the
clock (needs `adb root`); `settime.sh auto` restores it.

- Use `jump.sh`, which turns the screen off first. A jump with the screen on, or after a force-stop,
  is read by the gap detector as "lock was down while the phone was in use" and the day becomes
  "The lock was off".
- Land at 06:59 and wait a minute so the lock starts on its own at 07:00 with a fresh heartbeat.
- Turn Do Not Disturb on (`cmd notification set_dnd priority`) before recording, or heads-up
  notifications cover the top of the clip.

States taken from the Roborazzi goldens instead (not reachable by hand): Home with no habits, signed-in
account row, sign-out confirm, final-form recap, full collection.
