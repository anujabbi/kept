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

## Open: needs the owner

Things the port could not settle alone. Each has a default in place so the app works meanwhile.

| # | Question | Default in the build |
|---|---|---|
| A1 | **Account copy mentions only Google.** The copy is final, but iPhone adds Sign in with Apple: "Your KEPT account uses your Google name and email. Nothing else." and the delete-account body both say Google. | The Android lines are shown unchanged; the Apple button says "Sign in with Apple". |
| A2 | **Deleting an account does not revoke the Sign in with Apple token.** App Store guideline 5.1.1(v) asks for it. It needs a server-side call to Apple with a client secret (a Supabase edge function), which does not exist. | Delete removes the Supabase user and the local session only. |
| A3 | **The signed-in session survives deleting and reinstalling the app** (it is in the Keychain). On Android a reinstall signs you out. | Left as iOS behaves. |
