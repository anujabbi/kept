# KEPT for iPhone: development plan

Written 2026-11-30 on the Mac mini. This is the starting brief for a **fresh Claude session on Fable 5.2**.
Read this file first, then the two inventories next to it:

- `docs/ios/INVENTORY-LOGIC.md`: domain rules, data model, background work, lock mechanics, notifications,
  analytics and account, with exact constants and file:line references into the Android code.
- `docs/ios/INVENTORY-UI.md`: navigation, design tokens, every screen and state, every animation with
  numbers, and the Sprig renderer.

## Goal

A native iPhone app that **replicates the Android app** (`main` @ 79bc543, v2.2) screen for screen, rule for rule,
and ships to the App Store. It uses the same Supabase project for accounts (Google + Apple sign-in) and the same
PostHog project. No habit data leaves the phone, as on Android.

## Ground rules from the owner (2026-11-30)

- **Skip the KEPT board** for this work. AGENTS.md's pipeline does not apply. Work on branch `ios-app`
  cut from `main`, in a worktree at `../kept-ios` so the root checkout stays on `main`.
  Open one PR per milestone (below) against `main`, and get the owner's go-ahead before merging.
- These three docs are **untracked files in the root checkout** (`/Users/anujabbi/code/kept/docs/ios/`).
  After creating the worktree, copy them into `../kept-ios/docs/ios/`, make them the first commit on `ios-app`,
  then delete the untracked copies from the root.
- **Use Fable 5.2** (`claude-fable-5-2`), for the session and for any subagents.
- **Replicate everything.** Where iOS can't do something the Android way, follow "Lock on iPhone" below.
  Anything else that has to differ must be raised with the owner first, not decided alone.
- **Before any iOS code: run the Android app and get the owner's sign-off on every screen and animation**
  (Phase 0).
- **Before starting the build, confirm with the owner that every prerequisite below is green.** List
  anything missing.
- Don't change the Android app, except Mac support in the helper scripts (Phase 0).
- The copy is final ("do not reword"): lift strings 1:1 from the `*Copy` objects.

---

## Prerequisites: status at hand-off

| # | Item | Status 2026-11-30 | Who |
|---|---|---|---|
| 1 | Homebrew, git 2.56, gh (logged in as anujabbi, SSH), Node 26 (fnm), Python 3.15 (uv), VS Code | ✅ | done |
| 2 | XcodeGen 2.49 | ✅ | done |
| 3 | JDK 17 (`/opt/homebrew/opt/openjdk@17`), Android cmdline-tools (`/opt/homebrew/share/android-commandlinetools`) | ✅ installed | done |
| 4 | Android SDK packages, emulator, AVD | ✅ Owner OK'd the licences 2026-11-30. SDK at `~/Library/Android/sdk` (platform 36, build-tools 36.0.0, platform-tools, emulator, `system-images;android-35;google_apis;arm64-v8a`). AVD `kept_api35` (pixel_7) created. `JAVA_HOME`/`ANDROID_HOME`/PATH in `~/.zshrc`; `local.properties` has `sdk.dir`. `bash ./gradlew assembleDebug` succeeds (7 min cold) and the app runs on the emulator (onboarding welcome screen, 2026-12-01). Mac gotchas for Phase 0: `gradlew` is committed without the executable bit (mode 100644), so run it as `bash ./gradlew` or fix with `git update-index --chmod=+x gradlew`; `scripts/emulator.sh` and `scripts/verify.sh` use Windows paths (`$LOCALAPPDATA`, `adb.exe`); the launcher activity is `com.zenai.kept/com.example.kept.MainActivity`. | done |
| 5 | **Xcode** (full app, not the CLT) | ✅ Xcode 27.2 (27B52) installed, selected and licence accepted (2026-11-30). ✅ iOS 27.2 Simulator runtime installed. | owner OK, then Claude |
| 6 | Apple ID signed in to Xcode → Settings → Accounts | ✅ Signed in (2026-11-30). No signing certificate yet: Xcode creates the Apple Development certificate on the first device build with automatic signing (`-allowProvisioningUpdates`). The team ID wasn't cached in Xcode prefs yet; read it from Xcode → Settings → Accounts, or ask the owner. | done |
| 7 | Apple Developer Program | ✅ enrolled. The repo's GitHub secrets hold `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`. A CI run on 2026-11-24 authenticated with them. | — |
| 8 | Team ID available locally | ✅ Known (2026-11-30). Not written here because the repo is public: it is `APPLE_TEAM_ID` in `.env` and in the GitHub secrets, and `DEVELOPMENT_TEAM` is set from there. | — |
| 9 | **A registered iPhone** | ✅ Registered 2026-11-30 (iPhone 11 Pro Max `iPhone12,5`, **iOS 26.6.2** ✓; the UDID is not written here because the repo is public, `xcrun devicectl list devices` shows it). ✅ Paired 2026-11-30 (`xcrun devicectl manage pair`). ✅ Developer Mode enabled (2026-11-30). | owner |
| 10 | Bundle IDs | Keep the spike's IDs: `com.zenai.kept.ios`, `.monitor`, `.shieldconfig`, `.shieldaction`. That matches any Family Controls request already filed. App Group `group.com.zenai.kept`. Confirm with the owner. | owner confirm |
| 11 | **Family Controls (Distribution) permission** for all 4 IDs | ✅ Granted to the account 2026-11-24 (Apple email). ✅ All 4 App IDs exist and have both **Family Controls (Development)** and **(Distribution)** ticked on the Capabilities tab (owner, 2026-11-30). Old provisioning profiles are now stale; Xcode regenerates them. So the spike's `-nofc` entitlements workaround isn't needed: use the full Family Controls entitlement everywhere. | done |
| 12 | `.env` in the repo root (POSTHOG_PROJECT_TOKEN, POSTHOG_HOST, SUPABASE_PUBLISHABLE_KEY; SUPABASE_URL and GOOGLE_WEB_CLIENT_ID have defaults) | ✅ In place 2026-11-30 (gitignored). PostHog token and host, Supabase URL and key are all set. GOOGLE_WEB_CLIENT_ID is absent and uses its default. The new worktree needs its own copy: `cp ../kept/.env ../kept-ios/.env`. | done |
| 13 | Google **iOS** OAuth client for `com.zenai.kept.ios` in GCP project 879061011325. Its client ID added to Supabase → Auth → Google → Authorized Client IDs. | ✅ Client ID `879061011325-ufbi763me3t020jrtnij6lafgl4r9e1g.apps.googleusercontent.com` (2026-11-30). URL scheme for Info.plist (reversed): `com.googleusercontent.apps.879061011325-ufbi763me3t020jrtnij6lafgl4r9e1g`. Put it in `.env` as `GOOGLE_IOS_CLIENT_ID`. ✅ Owner added it to Supabase Google Client IDs (2026-11-30). | — |
| 14 | Supabase Apple provider: `com.zenai.kept.ios` listed under Client IDs (native sign-in) | ✅ `/auth/v1/settings` shows `apple: true`, `google: true` (checked 2026-11-30). ✅ Owner confirmed `com.zenai.kept.ios` is in the Apple Client IDs (2026-11-30). | — |
| 15 | Account deletion server side: the `delete_my_account()` RPC and `profiles` migration | ✅ Deployed. An anonymous call returns `42501 permission denied for function delete_my_account`, not `PGRST202` (missing function), checked 2026-11-30. The client code is still only on branch `issue-195-delete-account`; port that flow. | done |
| 16 | App Store Connect app record ("KEPT", bundle `com.zenai.kept.ios`) | ❌ Needed by Milestone 9. | owner |

How to check the items Claude can verify:
- `xcodebuild -version`
- `security find-identity -v -p codesigning`
- `xcrun devicectl list devices`
- `.env` keys present, without printing their values
- `curl $SUPABASE_URL/auth/v1/settings -H "apikey: $KEY"`: the `external.apple` and `external.google` flags

---

## Phase 0: Run Android and get owner sign-off on screens and animations (gate)

1. **Make the helper scripts work on macOS.** `scripts/emulator.sh` and `scripts/verify.sh` hard-code Windows
   paths (`$LOCALAPPDATA`, `adb.exe`). Add a macOS branch:
   `SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}` and executables without `.exe`.
   This is the only Android-side change, and it goes in its own small PR.
2. **Install the SDK**, after the owner's OK on the licences:
   - `sdkmanager "platform-tools" "emulator" "platforms;android-36" "platforms;android-35" "build-tools;35.0.0" "system-images;android-35;google_apis;arm64-v8a"`
   - `avdmanager create avd -n kept_api35 -k "system-images;android-35;google_apis;arm64-v8a" -d pixel_7`
   - `local.properties` with `sdk.dir=/Users/anujabbi/Library/Android/sdk`
   - `JAVA_HOME=/opt/homebrew/opt/openjdk@17`
3. **Build and install.**
   - `./gradlew assembleDebug`, then install it.
   - Grant the special permissions with adb (README "Granting the special permissions").
   - Launch with `--ez seed true` for the seeded state.
   - Use `lock_from`/`due` to force lock states.
4. **Capture.**
   - A screenshot of every screen and state in INVENTORY-UI.md §4: onboarding 0–7, home empty / partial / done /
     late / with weekly, lock (habits / open / night / weekly), break (normal / last resort), all 6 recap outcomes,
     promise moment, evolve, collection + share sheet, settings + every dialog, promises, promise page, history,
     exceptions, permissions.
   - An `adb shell screenrecord` clip of every animation in §2: sky ramp, Sprig rise, break intro + countdown fade,
     recap bar / knob / petals, moments pop / ring / petals, promise-save cheer, onboarding slide, Sprig
     hop / follow / pet / sleep / blink.
   - **Turn animator scales back to 1** first: `emulator.sh` sets them to 0.
5. **Present for sign-off.** Put everything in one page the owner can scroll through (an Artifact works well):
   each capture beside the planned iOS treatment, with the iOS differences marked (see the next section).
   **Get explicit sign-off before Milestone 1.** Record the decisions in `docs/ios/DECISIONS-IOS.md`.

The Roborazzi goldens (`app/src/test/screenshots/`, 316 PNGs) are the pixel reference for iOS snapshot tests
later. Note which golden matches each screen.

---

## Lock on iPhone: the designed differences (confirm in Phase 0)

The Screen Time API cannot do what Android's foreground watcher does. Planned treatment:

1. **Enforcement.** One `ManagedSettingsStore` (named "kept").
   - Shield on: `shield.applicationCategories = .all(except: exceptions.applicationTokens)` and
     `shield.webDomainCategories = .all(except: exceptions.webDomainTokens)`.
   - Shield off: clear the store.
   - The main app recomputes after every tick, undo, settings change and foreground. It uses the same
     `LockPolicy` port as everywhere else.
2. **Schedules** (`DeviceActivityCenter`).
   - `daily`: lockFrom→due. It may wrap past midnight; split it in two if needed.
   - `night`: nightFrom→nightUntil.
   - `breakEnd`: a one-off from break start to break end, minimum 15 min. That's fine for 15/30/60.
   - `rollover`: 00:00–00:15.
   - The **monitor extension** reads the App Group store, runs `LockPolicy`, applies or clears shields, runs
     rollover at `rollover.intervalDidStart`, and posts the recap and must-do notifications.
3. **Shield screen** (ShieldConfiguration extension).
   - Background lockRamp night `#2B2760`, Sprig GUARD icon (a pre-rendered PNG of the Sprig art).
   - Title and subtitle come from the same copy: "{App} can wait." (from `Application.localizedDisplayName`)
     / "Finish your promised habits to unlock."; night: "It's shutdown time." / "Apps open at {t}.";
     weekly: the WeeklyLockCopy headline.
   - Buttons: primary "Open KEPT", secondary "Not now".
4. **Shield action** extension.
   - "Open KEPT" → post an immediate local notification "Tap to open KEPT" that deep-links to `kept://locked`,
     and return `.defer`. Apple gives no direct way to open the app from a shield.
   - "Not now" → `.close`.
   - It also bumps a `lock_shown` counter in the App Group, which the app flushes to PostHog.
5. **In-app "Locked" screen** (route `locked`). It replaces Android's LockActivity: the same Lock faces
   (habits / weekly / night / open), tickable rows, "Break the lock" → BreakLockScreen, and the Promise-kept
   moment. It opens from the deep link, and Home shows a "Locked" banner while a lock holds.
   - "Open {App}" isn't possible. The OPEN face says "Apps are open." with a "Done" button.
   - The Phone button is dropped, because Phone is never shielded.
6. **Exceptions.** `FamilyActivityPicker` stores a `FamilyActivitySelection` (Codable) in the App Group.
   The screen keeps the Android title and copy and lists `Label(token)` rows. The "Always open" chips become
   a note: "Phone, Messages… and emergency calls are never locked."
   - Open question for the owner: should Messages, Maps, Camera and Clock be shielded by default? iOS can't
     exempt them by bundle ID without the user picking them. Offer to pre-select nothing and add a hint.
7. **Permissions.** Three cards:
   - Screen Time (Required): `AuthorizationCenter.shared.requestAuthorization(for: .individual)`.
   - Notifications (Recommended).
   - Camera (For photo habits).
   Revoking Screen Time during the daily window records a protection gap ("A lock permission was off"),
   detected on foreground and in monitor callbacks.
8. **Dropped as Android-only:** the ongoing lock notification, service-restart ladder, gap evidence,
   battery/overlay/usage permissions, the `lockedMillis` accrual, and the events
   `service_restart_attempted` and `lock_off_notification_shown`.
9. **Added for iOS:** Sign in with Apple (guideline 4.8), the `kept://` URL scheme, and an App Group store.

---

## Architecture

```
ios/
  project.yml                 XcodeGen spec (committed); KEPT.xcodeproj is generated, gitignored
  Config/                     xcconfigs: Debug/Release, DEVELOPMENT_TEAM, keys from .env via a build script
  Packages/
    KeptCore/                 SwiftPM, pure Swift, no UIKit. Ports core/domain/* 1:1 (rules, layouts, *Copy).
                              Tests: port of the 400 domain tests (Swift Testing). Runs with `swift test`.
    KeptData/                 GRDB on the App Group container, schema = Android v10 minus Android-only
                              columns; repositories, HabitActions actor, RolloverRunner, prefs (App Group
                              UserDefaults), DebugSeeder. Tests: port of the 61 data tests (in-memory DB).
    KeptLock/                 FamilyControls/ManagedSettings/DeviceActivity glue shared by app + extensions:
                              ShieldApplier, ScheduleBuilder, AuthorizationWatcher.
    KeptUI/                   Tokens, fonts, type scale, Sky/Hill scaffold, components, DaybreakIcons,
                              Sprig renderer + motion, petals, share card. Snapshot tests vs Android goldens.
  App/                        SwiftUI app: navigation shell, feature screens, view models, notifications,
                              account (Supabase + Google + Apple), analytics (PostHog, gated)
  Monitor/                    DeviceActivityMonitor extension (keep under ~6 MB: KeptCore + KeptData only)
  ShieldConfig/               ShieldConfigurationDataSource extension
  ShieldAction/               ShieldActionDelegate extension
  Resources/Fonts/            the 5 Bricolage Grotesque TTFs + OFL.txt (copied from app/src/main/res/font)
```

**Platform and tooling**
- iOS 17.0 minimum, iPhone only, portrait, light mode forced (`UIUserInterfaceStyle = Light`).
- Swift 6, strict concurrency. Actors replace the Kotlin mutexes. Inject a `Clock` protocol everywhere.

**Swift packages**
- GRDB.swift
- supabase-swift (Auth + PostgREST for the delete RPC)
- GoogleSignIn-iOS
- posthog-ios
- swift-snapshot-testing (tests only)

**Config:** `.env` → generated `Secrets.xcconfig` (gitignored) → Info.plist keys. A blank key makes PostHog a no-op
and turns sign-in into an error, as on Android.

**Debug:** launch arguments `-seed`, `-lockFrom N`, `-due N`, and a debug menu (long-press on the Settings title,
debug builds only) to fake the clock.

**Signing:** automatic, team from `DEVELOPMENT_TEAM`.
- Entitlements: Family Controls on all 4 targets, App Groups, Sign in with Apple (app).
- Keep a `-nofc` entitlements variant, as the spike did, so CI can build without the distribution permission.

---

## Milestones (one PR each, on `ios-app`, in this order)

Each milestone states what "done" means. Verify it yourself, on the Simulator with the iOS simulator tools, or
on the owner's iPhone for anything involving the lock, before calling it done.

**M0: Skeleton**
- XcodeGen project with the 4 targets and 4 packages, fonts, App Group, entitlements, `.env` plumbing, and a CI
  workflow `ios.yml` (build + `swift test` on the GitHub macOS runner, using the existing ASC secrets).
- Done when: the app builds and launches in the Simulator; all 4 targets sign for the owner's device; CI is green.

**M1: KeptCore**
- Port every rule, layout and copy object from `core/domain` (≈3.5k lines), plus the 400 tests, test for test.
- Done when: `swift test` passes all ported tests. A table in the PR maps each Kotlin test file to its Swift file
  and gives the counts.

**M2: KeptData**
- GRDB schema, repositories, HabitActions, RolloverRunner, prefs, DebugSeeder; the 61 data tests.
- Done when: the tests pass, and rollover across a simulated week matches the Android RolloverEngine fixtures.

**M3: KeptUI foundation**
- Tokens, type, SkyScaffold/Hill, components, DaybreakIcons (paths verbatim), the Sprig renderer (paths
  verbatim, all forms, outfits and poses, the motion loop, interactions, reduce motion), petals, share card.
- Done when: snapshot tests of Sprig (7 forms × 6 poses) and the components sit side by side with the Android
  goldens, and the owner approves them.

**M4: Screens**
- Onboarding (with Apple + Google sign-in), Home (with weekly), Promises, PromisePage, WeeklyGoalEdit, Settings
  and every dialog, History, Collection + share sheet, Recap (all outcomes + animation), Promise-kept moment,
  Sprig evolves.
- Done when: every screen and state in INVENTORY-UI.md §4 has a Simulator screenshot beside its Android capture
  from Phase 0, and every animation in §2 has been checked against its Android recording. Present these to the
  owner.

**M5: Lock**
- Authorization, the exceptions picker, ShieldApplier, schedules, the monitor extension (including rollover), the
  shield config/action extensions, the in-app Locked screen and Break flow, BreakCap/write-off, lock-change
  confirms, protection gaps.
- Done when: on the owner's iPhone, the #186 checklist passes —
  - the lock starts on schedule with the app closed;
  - shielded apps show our shield while exceptions, Phone and Messages open;
  - the lock survives a reboot and a force-quit;
  - "Done" lifts the shields at once;
  - break → unlock for N min → re-lock;
  - night lockdown;
  - cheating attempts are noted.

**M6: Notifications**
- The reminder ladder (rescheduled on every state change, with Mark done / Done: {title} / Open KEPT actions),
  recap, day complete, must-do, protection lost, and deep links.
- Done when: each notification fires at the right time with the right copy on the device. Mark done from the
  notification ticks the habit and lifts the shields.

**M7: Account**
- Google and Apple sign-in through Supabase, sign out, delete account (the #195 flow), and the error copy.
- Done when: all three work against the real Supabase project; the account row shows name and email; deleting
  removes the auth user and keeps the local habits.

**M8: Analytics**
- The gated PostHog client, super properties, every event and screen from INVENTORY-LOGIC.md §6, and the
  `lock_shown` flush from the App Group.
- Done when: the events show up in PostHog from a debug build, and nothing is captured with analytics off.

**M9: Ship**
- App icon (the Daybreak icon from #155), launch screen, privacy manifest (`PrivacyInfo.xcprivacy`),
  App Store privacy labels, screenshots, the listing (adapted from `docs/growth/PLAY-LISTING.md`), and review
  notes explaining the Family Controls use. Then a TestFlight build, then App Store submission.
- Done when: the build is in TestFlight and the owner has walked it on their phone.
- Submission needs the Family Controls distribution permission (prerequisite #11).

Suggested order of attack: M0–M3 need only the Simulator, so they can start while the owner's iPhone and the
Family Controls permission are pending. M5 needs the device.

---

## Open questions to settle with the owner in Phase 0

1. Is the treatment in "Lock on iPhone" (shield + in-app Locked screen + notification hop) acceptable?
2. What is the default exception set on iOS? Nothing pre-picked, plus a hint?
3. Bundle IDs: keep `com.zenai.kept.ios*`? What's the Family Controls request status?
4. Is the #195 delete-account migration deployed to Supabase? If not, deploy it now (iOS needs it for review),
   or ship iOS v1 without accounts?
5. App Store name and listing: "KEPT"? The same age rating as Play?
6. Should iOS share the Android version number (2.2), or start at 1.0?

## Kick-off prompt for the new session

> Read `docs/ios/IOS-PLAN.md` and the two inventories in `docs/ios/`. Follow the plan's ground rules. Start by
> re-checking the prerequisites table, tell me what is still missing, then start Phase 0.
