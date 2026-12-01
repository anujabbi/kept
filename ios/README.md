# KEPT for iPhone

The plan, the Android inventories and the decisions are in `docs/ios/`.

## Build

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```
cd ios
xcodegen generate        # writes KEPT.xcodeproj and Config/Secrets.xcconfig (neither is committed)
open KEPT.xcodeproj       # scheme KEPT
```

`xcodegen generate` reads the repo's `.env` (see `.env.example`). Without one the app still builds:
the keys are blank, so analytics is quiet and sign-in shows an error. A device build also needs
`APPLE_TEAM_ID` in `.env` and the Apple ID signed in to Xcode; signing is automatic.

## Tests

```
cd ios/Packages/KeptCore && swift test     # likewise KeptData, KeptUI
ios/scripts/test-gen-secrets.sh
```

## Layout

| Path | What |
|---|---|
| `project.yml` | XcodeGen spec: the app and three lock extensions |
| `Config/` | xcconfigs; `Secrets.xcconfig` is generated from `.env` |
| `Entitlements/` | Family Controls and the app group for all four targets, Sign in with Apple for the app |
| `App/` | the SwiftUI app |
| `Monitor/`, `ShieldConfig/`, `ShieldAction/` | the Screen Time extensions |
| `Packages/KeptCore` | rules, layouts and copy, ported from Android's `core/domain` |
| `Packages/KeptData` | storage in the App Group container |
| `Packages/KeptLock` | Screen Time glue shared by the app and the extensions |
| `Packages/KeptUI` | tokens, fonts, components, Sprig |
