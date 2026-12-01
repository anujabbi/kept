# iOS decisions

Decisions that make the iPhone app differ from Android, with who decided and when.

## Phase 0 sign-off (owner, 2026-12-01)

The owner walked the sign-off page and accepted the iPhone treatment and all six proposed answers
("Yes, all six"). The "Lock on iPhone" section of IOS-PLAN.md is therefore the agreed design.

Sign-off page: https://claude.ai/artifact/KZU9MBuYfnAWw8eQEFKduX

| # | Question | Answer | Decision |
|---|---|---|---|
| 1 | Lock treatment | System shield + "Open KEPT" notification hop + in-app Locked screen; rows are not tickable on the shield | accepted 2026-12-01 |
| 2 | Default exceptions | Nothing pre-picked, with a hint to add Messages, Maps, Camera, Clock | accepted 2026-12-01 |
| 3 | Bundle IDs | `com.zenai.kept.ios`, `.monitor`, `.shieldconfig`, `.shieldaction`; app group `group.com.zenai.kept` | accepted 2026-12-01 |
| 4 | Time picker | iPhone wheel picker inside the KEPT dialog card, not a port of the Android clock dial | accepted 2026-12-01 |
| 5 | App Store name and rating | "KEPT", same age rating as Play | accepted 2026-12-01 |
| 6 | Version | Start at 1.0 | accepted 2026-12-01 |

## Android behaviour copied as is (raised at sign-off, no objection)

- Marking a must-do weekly session done on the lock screen dismisses the lock with no moment; the
  "Promise kept" moment plays the next time KEPT opens.

## Android behaviour not copied (raised at sign-off, no objection)

- Settings content scrolls under the status bar clock. iPhone keeps content clear of the status bar.
