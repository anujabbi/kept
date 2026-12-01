# iOS decisions

Decisions that make the iPhone app differ from Android, with who decided and when. Nothing here is
final until the owner signs off Phase 0.

## Pending owner sign-off (asked 2026-12-01)

Sign-off page: https://claude.ai/artifact/KZU9MBuYfnAWw8eQEFKduX

| # | Question | Proposed | Decision |
|---|---|---|---|
| 1 | Lock treatment | System shield + "Open KEPT" notification hop + in-app Locked screen; rows are not tickable on the shield | pending |
| 2 | Default exceptions | Nothing pre-picked, with a hint to add Messages, Maps, Camera, Clock | pending |
| 3 | Bundle IDs | `com.zenai.kept.ios`, `.monitor`, `.shieldconfig`, `.shieldaction`; app group `group.com.zenai.kept` | pending |
| 4 | Time picker | iPhone wheel picker inside the KEPT dialog card, not a port of the Android clock dial | pending |
| 5 | App Store name and rating | "KEPT", same age rating as Play | pending |
| 6 | Version | Start at 1.0 | pending |

## Android behaviour copied as is (noted during the Phase 0 walk)

- Marking a must-do weekly session done on the lock screen dismisses the lock with no moment; the
  "Promise kept" moment plays the next time KEPT opens.

## Android behaviour not copied

- Settings content scrolls under the status bar clock. iPhone keeps content clear of the status bar.
