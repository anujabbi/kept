# KEPT for iPhone: where it stands

Written 2026-12-01, at the end of the build session. Branch `ios-app`, PR
[anujabbi/kept#260](https://github.com/anujabbi/kept/pull/260).

The whole Android app (v2.2, `main` @ 79bc543) is ported. It builds, signs for the owner's iPhone,
and runs in the Simulator from onboarding to the nightly recap. What it has **not** done is run on a
real iPhone: the lock is built on Apple's Screen Time, which does not work in the Simulator. That
run, and real sign-in, are the owner's.

## By milestone

| | Milestone | State | Checked how |
|---|---|---|---|
| M0 | Skeleton | Done | Builds, launches, signs for the device, CI. |
| M1 | KeptCore (rules, layouts, copy) | Done | Run against the real Kotlin on about 1.28 million calls; 399 of the 400 Android domain tests ported and passing. |
| M2 | KeptData (store, actions, rollover) | Done | The Android data tests ported and passing; two real processes sharing one database file. |
| M3 | KeptUI (tokens, text, components, Sprig) | Done | Every Sprig form and pose laid over the Android goldens (anti-aliasing apart); the parts sheets likewise. |
| M4 | Screens | Done | Every state the Android screenshot tests draw is drawn here and laid over the same golden; the main paths walked by hand in the Simulator. |
| M5 | Lock | **Built, not run** | The decision, schedules and enforcer are tested on a Mac with a fake Screen Time. Nothing that touches the real API has run. See `LOCK-DEVICE-CHECKLIST.md`. |
| M6 | Notifications | Built, partly run | Scheduling checked against the real notification centre on a simulator (rungs pending as planned, one fired on the minute). A button handled in the background has not been tried. |
| M7 | Account | Built, not run against Supabase | Google, Apple, sign out and delete tested against fakes and against the Supabase SDK over a faked network. No real sign-in. |
| M8 | Analytics | Built, nothing verified in PostHog | The gate and every event name are tested. Whether events arrive in PostHog has not been looked at. |
| M9 | Ship | Partly | Icon, launch screen, privacy manifests, listing draft and review notes are in. No TestFlight build: the App Store Connect record does not exist yet. |

## What the owner needs to do

1. **Run the lock on the iPhone**: `docs/ios/LOCK-DEVICE-CHECKLIST.md`, step by step, with what to
   expect at each. This is the real test of M5.
2. **Try a real sign-in** with Google and with Apple, then Settings → Delete account.
3. **Answer the open questions** at the end of `DECISIONS-IOS.md`. Each has a default in the build.
4. **Read the iPhone-only wording** in `ios/Packages/KeptCore/Sources/KeptCore/IPhoneCopy.swift`.
5. **Create the App Store Connect record** (name "KEPT", bundle `com.zenai.kept.ios`) when ready
   for TestFlight, and approve `APP-STORE-LISTING.md`.
6. **Review and merge the PR.** It needs a `/approve` comment for the `review-recorded` check.

## Tests

Every package tests on a Mac with `swift test` (see `ios/README.md`). Counts at the end of the
session are in the PR description. The Android tests were ported test for test wherever they do
not need Android itself; each package's port lists what was left out and why in its commit history
and in the notes below.

Not ported, by kind:

- **Android-only machinery**: the service-restart ladder, Room migrations 1→10 (the iPhone store
  starts at the final schema; the properties of that schema the migration tests protect are
  asserted), the installed-apps list and its search, the adaptive launcher icon's layers.
- **Compose semantics**: checks that read the accessibility tree (TalkBack roles, action labels) are
  asserted on the data a view is built from, not on a rendered tree.
- **Instrumented tests** (`app/src/androidTest`): they need a device. Their iPhone counterparts
  would be XCUITests on a phone; none are written.

## Known gaps

- **Rollover analytics from the monitor extension.** When the extension closes a day with the app
  shut, no `rollover` event is sent (the extension has no analytics client). Android sends it from
  its background worker.
- **Dynamic Type** does not scale the text (open question U1).
- **iOS 17 to 25** have only been compiled for. Everything was run on iOS 27.2 (Simulator).
- **A reminder's wording is fixed when it is scheduled**, so a reminder for tomorrow cannot name
  tomorrow's streak (open question R1).
- **Text is about 1–2% wider than on Android** at some sizes, so a line that only just fits on
  Android can break one word earlier here.
- **App Store screenshots** are drafts waiting on the owner's review
  (`docs/ios/app-store/screenshots/`, listed in `APP-STORE-LISTING.md`). The lock scene shows
  KEPT's Locked screen: a picture of Apple's shield needs a capture from a real phone.

## How to run it

```
ios/scripts/run-sim.sh -fresh                        # onboarding from the start
ios/scripts/run-sim.sh -seed -screenTimeGranted      # demo data: 12-day streak, two habits
```

On the phone, plugged in and unlocked: `ios/scripts/run-device.sh` (add `-fresh` for a clean
install). Or open `ios/KEPT.xcodeproj` (after `xcodegen generate`), pick the iPhone, Run.
