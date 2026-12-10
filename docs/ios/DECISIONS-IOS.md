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

## Android 2.3 and 2.3.1 (2026-12-10)

What Android gained between the port's base (2.2, `79bc543`) and 2.3.1 (`0370ca8`), and how each
piece came across. Delete account (#195) was already in the port.

- **"Leave KEPT?" is not ported (#273).** Android asks before the system Back button leaves the app
  from Home. An iPhone has no Back button and no way for an app to be asked before it is left, so
  there is nothing to confirm.
- **A restore is detected by a mark that backups leave behind (#319).** Android's backup agent is
  told when a restore finishes. An iPhone app is never told: an iCloud or computer backup puts the
  store back before KEPT first runs. So the note is turned round. Every install writes an empty
  file, `install-mark`, into the App Group container, flagged to be left out of every backup, and
  records in the store that it did. A store that says it was marked, on an install with no mark,
  came from a backup, and "Welcome back." is asked. A store no marking build has opened (a new
  install, or an update from 1.0 build 1) is adopted without asking: an update is not a restore.
- **Nothing runs behind the question, the monitor extension included.** Android holds back its lock
  service, rollover and reminders. Here the app's resume, state-change and day-change paths return
  early while the question is open, and so does the Screen Time monitor's wake-up, which would
  otherwise shield apps from restored habits with KEPT not even open.
- **"Start fresh" also clears what Android has no equivalent of**: the notification ledger and the
  saved break timer, both in `UserDefaults`, and the signed-in session in the Keychain (open
  question A3 is about that session surviving a reinstall; after "Start fresh" it does not).
- **The body line says "your iPhone" and "iOS"** (`IPhoneCopy.restoreBody`): "KEPT was on your
  iPhone before, and iOS brought back what you had." Same length as Android's, so it breaks into
  the same two lines.
- **Sprig's box on the restore sky is cut to the sky's remaining height.** Compose shrinks the
  150dp box to what is left of the 220dp sky (about 145dp), which is what puts the hill's edge
  across his face. SwiftUI would let him overflow, so the height is set to the same number.
- **Leaving the question or onboarding fades, 700 ms.** Android's navigation fades one destination
  out and the next in. The iPhone shell swapped them in one frame; it now fades the same way. The
  first screen after launch still just appears.
- **The review ask is Apple's sheet (#270).** `AppStore.requestReview(in:)` stands in for Play's
  in-app review flow, at the same two moments (the first kept day carried on from, each new Sprig
  form carried on from), each claimed once ever before the request goes out. Apple also limits the
  sheet to three showings a year per person and shows nothing in TestFlight builds; KEPT never
  looks at the outcome, as on Android. "KEPT is covered" on Android means its activity is not
  resumed; here it means the Locked screen is up over the tabs or KEPT is not the app in front.
- **"Rate KEPT" always shows, and opens the App Store's write-a-review page.** Android hides the
  row when Google Play is not installed. Every iPhone has the App Store, so the row is always
  there, in its own card under History. It opens
  `https://apps.apple.com/app/id<ID>?action=write-review`. The id is the app's numeric Apple ID,
  set as `APP_STORE_ID` in `ios/Config/Base.xcconfig` (it is public, so it is committed). Until the
  App Store Connect record exists it is blank, and the row does nothing when tapped.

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
| B1 | **Does a phone-to-phone transfer leave the install mark behind?** The restore question (#319) relies on a file the system keeps out of backups. iCloud and computer backups leave it out. Whether Quick Start's direct transfer does too has not been tried; it needs two iPhones. | Treated like a backup. If the transfer copies the mark, KEPT carries on with the transferred data without asking, as it did before the question existed. |
| B2 | **Do exceptions picked on the old iPhone still work after a restore to a different one?** The picks are Screen Time tokens, which may only mean something on the phone that made them. | "Restore what I had" keeps them as they are. If they turn out dead, they can be picked again on the Exceptions page. |
| S1 | **The App Store ID is blank** until the App Store Connect record exists (#266). "Rate KEPT" needs it. | The row shows and does nothing. Set `APP_STORE_ID` in `ios/Config/Base.xcconfig` before the first App Store build. |
