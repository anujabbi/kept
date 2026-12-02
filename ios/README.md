# KEPT for iPhone

The plan, the Android inventories, how the code is organised and why it differs from the plan
where it does are in `docs/ios/` (`IOS-PLAN.md`, `ARCHITECTURE.md`, `PORTING.md`,
`DECISIONS-IOS.md`). What the owner still has to check on a real iPhone is in
`docs/ios/LOCK-DEVICE-CHECKLIST.md`.

## Build and run

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```
cd ios
xcodegen generate        # writes KEPT.xcodeproj and Config/Secrets.xcconfig (neither is committed)
open KEPT.xcodeproj       # scheme KEPT
```

or, with a Simulator booted:

```
ios/scripts/run-sim.sh -seed -screenTimeGranted     # demo data, skips onboarding
ios/scripts/run-sim.sh -fresh                       # a clean install, onboarding from the start
```

or, with an iPhone plugged in, unlocked and in Developer Mode:

```
ios/scripts/run-device.sh                           # build, install and open it on the iPhone
ios/scripts/run-device.sh -lockFrom 845 -due 905    # and set the lock to run 14:05 to 15:05
```

`xcodegen generate` reads the repo's `.env` (see `.env.example`). Without one the app still builds:
the keys are blank, so analytics is quiet and sign-in shows an error. A device build also needs
`APPLE_TEAM_ID` in `.env` and the Apple ID signed in to Xcode; signing is automatic.

Launch arguments a debug build understands: `-seed`, `-lockFrom N` and `-due N` (minutes of day),
`-screenTimeGranted` (the Simulator has no Screen Time; this only makes the screens behave as if
access had been given, the shields still cannot run there).

## Tests

Every package tests on a Mac with `swift test`, no Simulator needed:

```
for p in KeptCore KeptData KeptUI KeptLock KeptNotify KeptAnalytics KeptAccount KeptFeatures; do
  (cd ios/Packages/$p && swift test)
done
ios/scripts/test-gen-secrets.sh
```

The screen tests draw each screen in a given state and lay it over the Android screenshot of the
same state (`app/src/test/screenshots/`). Set `KEPT_RENDER_DIR` to keep the drawings.

## Layout

| Path | What |
|---|---|
| `project.yml` | XcodeGen spec: the app and three Screen Time extensions |
| `Config/` | xcconfigs; `Secrets.xcconfig` is generated from `.env` |
| `Entitlements/` | Family Controls and the app group for all four targets, Sign in with Apple for the app |
| `App/` | the app target: builds the real services and hosts the root view |
| `Monitor/`, `ShieldConfig/`, `ShieldAction/` | the Screen Time extensions |
| `Packages/KeptCore` | rules, layouts and copy, ported from Android's `core/domain` |
| `Packages/KeptData` | the SQLite store in the App Group container, repositories, rollover |
| `Packages/KeptUI` | tokens, text, components, icons, Sprig, moments |
| `Packages/KeptFeatures` | every screen and view model, and the navigation shell |
| `Packages/KeptLock` | Screen Time: the decision, the enforcer, authorization, exceptions |
| `Packages/KeptNotify` | local notifications |
| `Packages/KeptAnalytics` | the analytics gate and names; PostHog client |
| `Packages/KeptAccount` | the account: Supabase with Google and Apple sign-in |
| `Tools/kotlin-diff` | the harness that compared the Swift rules with the Kotlin ones |
