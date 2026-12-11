# KEPT for iPhone: where it stands

Written 2026-12-01, at the end of the build session. Branch `ios-app`, PR
[anujabbi/kept#260](https://github.com/anujabbi/kept/pull/260).

The whole Android app (v2.2, `main` @ 79bc543) is ported. It builds, signs for the owner's iPhone,
and runs in the Simulator from onboarding to the nightly recap. What it has **not** done is run on a
real iPhone: the lock is built on Apple's Screen Time, which does not work in the Simulator. That
run, and real sign-in, are the owner's.

## Caught up to Android 2.3.1 (2026-12-10)

Android moved from 2.2 to 2.3.1 (`main` @ 0370ca8) after the port. What it gained, and where it
stands on iPhone:

| Android change | iPhone | Checked how |
|---|---|---|
| Delete account (#195) | Already in the port | Its tests; the delete and sign-out confirms drawn over the Android goldens. |
| Rate KEPT: the review ask after the first kept day and each new Sprig form, and the Settings row (#270) | Ported, with Apple's review sheet and the App Store's write-a-review page | Android's tests ported; the Settings end drawn over the Android golden; in the Simulator, the sheet came up after "Promise kept." was carried on from, and the moment was recorded as asked. |
| "Welcome back.": Start fresh or Restore what I had, after a backup is restored (#319) | Ported; a restore is detected differently (see `DECISIONS-IOS.md`) | Android's tests ported; the screen drawn at two widths and three text sizes and laid beside Android's; both choices walked in the Simulator against the Android emulator, recorded frame by frame. |
| "Leave KEPT?" on Back (#273) | Not ported: an iPhone has no Back button | - |
| The backup agent, R8 and the Play listing | Android only | - |

Two things from this round only a real iPhone can show: whether the review sheet and the restore
question behave on a device as they do in the Simulator, and open questions B1 and B2 in
`DECISIONS-IOS.md` (a phone-to-phone transfer, and exceptions after a restore to another iPhone).
To see the restore question without a backup: delete `install-mark` from the App Group container
of a Simulator install that has habits, and open KEPT.

## The App Store release: submitted, waiting for review (2026-12-10)

In the repo and ready: 1.0 (1) builds and archives in the Release configuration; the icon, launch
screen, privacy manifests and the export-compliance answer are in; Family Controls (Distribution)
is granted on all four App IDs; `APP_STORE_ID` is set, so "Rate KEPT" opens the listing; the eight
screenshots are in `docs/ios/app-store/screenshots/` at 6.9" and 6.5".

In App Store Connect (the record is "Habits vs Doomscroll", Apple ID 6838546576, SKU `kept-ios`),
entered from `APP-STORE-LISTING.md` on 2026-12-10:
subtitle, promotional text, description, keywords, the review notes, "Sign-in required" unticked,
categories Productivity and Health & Fitness, content rights (no third-party content), price free,
availability United States and India (the same two as Play, #299), support URL
`https://kepthabits.app`, the copyright line, the privacy policy URL, and the privacy answers. The
age questionnaire is answered None or No throughout and Apple computes
4+, which the owner chose to keep.

Build 1.0 (1) was uploaded on 2026-12-10 from Xcode's Organizer (Distribute App, App Store
Connect). Xcode signed it with the team's Apple Distribution certificate and made the four "iOS
Team Store Provisioning Profile" profiles itself. `xcodebuild -exportArchive` run from a script
stops at "No Accounts" on this Mac even with the account signed in to Xcode 27, so the Organizer
is the way that works until the TestFlight job in #266 has an App Store Connect API key.

**Version 1.0 (build 1) was submitted for App Review on 2026-12-10** and is "Waiting for
Review". It is set to release by itself once approved, in the United States and India. On the
way in, the owner uploaded the screenshots and gave the review contact a phone number, the
regulated medical device question was answered "No" (App Compliance asks it of every app in
Health & Fitness, KEPT's secondary category), and the App Privacy answers were published.

What to know while it waits:

1. **The screenshots in review are not the ones in the repo.** App Store Connect now requires the
   "iPhone with Dynamic Island (medium display)" set: 6.1" or 6.3", 1206 x 2622 or 1179 x 2556.
   The 6.9" and 6.5" sets in `docs/ios/app-store/screenshots/` are optional sizes. For this
   submission the eight 6.9" files were scaled down to 1206 x 2622 (the two shapes differ by
   under 0.1%). `scripts/app-store-screenshots.swift` should learn the size so the set is
   rendered, not scaled, and the files should join the repo.
2. **A risk at review:** deleting an account does not revoke the Sign in with Apple token (#265,
   open question A2). Guideline 5.1.1(v) asks for it.

The same build is on TestFlight for the owner: an internal group named "Owner" holds build
1.0 (1) and takes each new upload by itself.

App Compliance also lists two China mainland filings (a security assessment and an AI-generated
content declaration). KEPT is sold in the United States and India only, so neither applies.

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
| M9 | Ship | Submitted, in review | Icon, launch screen, privacy manifests, listing and review notes are in. Build 1.0 (1) is on TestFlight and was submitted for App Review on 2026-12-10. It has not yet run on an iPhone. |

## What the owner needs to do

1. **Run the lock on the iPhone**: `docs/ios/LOCK-DEVICE-CHECKLIST.md`, step by step, with what to
   expect at each. This is the real test of M5.
2. **Try a real sign-in** with Google and with Apple, then Settings → Delete account.
3. **Answer the open questions** at the end of `DECISIONS-IOS.md`. Each has a default in the build.
4. **Read the iPhone-only wording** in `ios/Packages/KeptCore/Sources/KeptCore/IPhoneCopy.swift`.
5. **Install build 1.0 (1) from TestFlight** and do 1 and 2 on it: it is the build in review.
   The App Store Connect record exists and the listing is entered; what to know while the review
   waits is listed above.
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
