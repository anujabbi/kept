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

## M0 skeleton (2026-12-01)

Where the skeleton departs from the Architecture section of IOS-PLAN.md, and why.

- **The fonts live in the KeptUI package and are loaded by file, never registered by name.** The plan
  had them in `ios/Resources/Fonts/`. All five Android TTFs carry the same PostScript name
  (`BricolageGrotesque-96ptExtraBold`), so iOS, which finds registered fonts by name, would treat them
  as one font. `KeptFont` reads each file into a `CGFont` instead, and a test checks the five cuts
  really differ. Inside the package the same loader serves the app, previews and snapshot tests.
- **No `-nofc` entitlements variant.** Family Controls (Development and Distribution) is granted on
  all four App IDs (prerequisite 11), and CI builds unsigned, so there is nothing for it to work around.
- **CI reads no secrets.** The repo is public, so `ios.yml` runs on pull requests with an unsigned
  Simulator build and blank keys. The App Store Connect secrets are for the TestFlight job in M9,
  which will run on push only.
- **The team ID and the iPhone's UDID are not in the repo**, again because it is public. The team
  comes from `APPLE_TEAM_ID` in `.env` (or the CI secret) through `Config/Secrets.xcconfig`.
- **Third-party Swift packages arrive with the milestone that first uses them**: GRDB in M2,
  swift-snapshot-testing in M3, supabase-swift and GoogleSignIn in M7, posthog-ios in M8. M0 wires
  only the four local packages.
- **Apple's Screen Time name types are not `Sendable`**, so `LockNames` exposes them as computed
  properties rather than stored constants. No `@preconcurrency` or unsafe opt-outs.

## UI foundation (2026-12-01)

- **Text is drawn by `KeptText`, not SwiftUI `Text`.** SwiftUI balances a paragraph's last line and
  cannot be told not to, so headlines broke at different words from Android. `KeptText` breaks
  lines greedily and spaces them exactly with Core Text, the same on iOS 17 through 27.
- **Android's font scale is copied, not Dynamic Type.** Android's scale is not linear (at 2×, 16sp
  becomes 28dp but 40sp only 47dp); `\.keptFontScale` applies the same tables, which is why the
  large-font goldens match. Nothing feeds it from the system's text size setting yet, so the app
  shows the standard size whatever that setting says. Whether Dynamic Type should drive it is a
  question for the owner (see Open).
- **Corners are circular everywhere**, as Android draws them, not Apple's continuous curve.
- **A press shows a flat 10% overlay, not a ripple, and long-press to undo takes 0.5 s** (the iOS
  default) where Android takes 0.4 s.
- **Sprig's pet threshold keeps Android's pixel meaning** (about 6.7 pt on a 3× iPhone) so petting
  feels as it does on the reference phone.
- **Screens live in a Swift package (`KeptFeatures`), not in the app target**, so every screen can be
  rendered and tested on a Mac without the Simulator. The app target is the composition root.
- **Settings and Sprig's state live in the SQLite database, not `UserDefaults`.** The app and the
  monitor extension both write; one database gives real transactions between them.

## Lock (2026-12-01)

How the lock was built where the plan left room. None of this has run on a device yet; the
steps to check it are in `LOCK-DEVICE-CHECKLIST.md`.

- **Schedules never cross midnight.** A window that wraps is two schedules (`kept.daily` and
  `kept.daily.2`; night likewise), and a part shorter than Apple's 15-minute minimum is widened with
  one edge kept on the time that matters.
- **The break's schedule is the last 15 minutes of the break**, so its end wakes the monitor to
  put the shields back.
- **Only the app registers schedules; the monitor only reacts.** A monitor that registered
  schedules could wake itself in a loop.
- **The monitor closes any finished days on every wake-up**, not only just after midnight, so a
  missed midnight is caught at the next window edge.
- **A protection gap is recorded the moment Screen Time access is first seen to be off**, once a
  day. With access off the monitor may never run again, so waiting for the gap to close could file
  it under the wrong day.
- **The shield reads three small files** the app and monitor write into the App Group (its words,
  and Sprig as a picture); it never opens the database.
- **At night the shield shows Sprig asleep**, as Android's night lock screen does.
- **A picked category is stored as its apps.** Apps installed into that category later still lock.

## Open: needs the owner

Things the port could not settle alone. Each has a default in place so the app works meanwhile.

| # | Question | Default in the build |
|---|---|---|
| A1 | **Account copy mentions only Google.** The copy is final, but iPhone adds Sign in with Apple: "Your KEPT account uses your Google name and email. Nothing else." and the delete-account body both say Google. | The Android lines are shown unchanged; the Apple button says "Sign in with Apple". |
| A2 | **Deleting an account does not revoke the Sign in with Apple token.** App Store guideline 5.1.1(v) asks for it. It needs a server-side call to Apple with a client secret (a Supabase edge function), which does not exist. | Delete removes the Supabase user and the local session only. |
| A3 | **The signed-in session survives deleting and reinstalling the app** (it is in the Keychain). On Android a reinstall signs you out. | Left as iOS behaves. |
| U1 | **Should the iPhone's text size setting (Dynamic Type) scale KEPT's text?** Android follows the system font scale; the iPhone build has the same scaling built in but nothing drives it yet. | Standard size only. |
| C1 | **New wording for iPhone-only surfaces.** The Android copy is final, but some lines describe things an iPhone does differently (permissions, exceptions, the shield, the open face, the night sentence's "Phone, messages and maps still work"). | Written in one file for you to read and correct: `ios/Packages/KeptCore/Sources/KeptCore/IPhoneCopy.swift`, plus the permission names in `RequiredPermissions.swift`. |
| L1 | **If the phone is off when a break ends, apps stay open until the next schedule edge or until KEPT is opened.** A few extra "safety" schedules would close that hole (6 of Apple's 20 are used); the signed-off design names only four kinds. | Not added. |
| L2 | **"Open KEPT" on the shield works through a notification**, so with notifications denied the button does nothing but keep the shield up. Should onboarding treat notifications as required after all? | Notifications stay "Recommended". |
| L3 | **With Safari picked as an exception, websites are still shielded** unless picked too. | As the plan has it. |
| K1 | **The in-app Locked screen has no visible way back.** Android relies on the system Back button. A swipe from the left edge closes it, which is easy to miss. | Edge swipe only. A back arrow in the top-left corner, as the other pages have, is a small change if wanted. |
| K2 | **A started break can be kept in reserve**: start the 60 seconds, leave, come back later to an instant unlock. Android resets the wait whenever a locked app is opened again. | The wait restarts when the shield's "Open KEPT" is used again, not when the screen is reopened from Home's banner. |
| R1 | **A reminder scheduled for tomorrow cannot know tomorrow's streak**, because its wording is fixed when it is scheduled. | It uses Android's no-streak line ("2 hours left. Sprig is waiting."). |
| H1 | **Home shows an "Apps are locked" banner** (purple, with "Open") while a lock holds, including night lockdown. It is the way into the Locked screen from inside the app. | As built. |
