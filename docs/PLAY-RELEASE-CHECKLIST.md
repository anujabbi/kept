# Play Store release checklist

Everything that has to be true, declared or uploaded before KEPT can go out on Google Play.
Ticking these is a separate job from building the APK; this file exists so nothing here is
discovered the week of launch.

- **Package name:** `com.zenai.kept` (set as `applicationId`; the Kotlin source package is still
  `com.example.kept`, which Play never sees). It cannot be changed after the first upload.
- **Privacy policy URL:** `https://kepthabits.app/privacy-policy.html` (the
  `kept-site` repo on GitHub Pages with the custom domain `kepthabits.app`, see #192; the old
  `anujabbi.github.io/kept-site/` URLs redirect there). Keep that page in sync with `docs/privacy-policy.html` in this repo. Put the live
  URL in Play Console → Policy → App content → Privacy policy, and in the store listing.
  **The URL must be live before the first review submission.**

## 1. Signing

- Generate the upload keystore once, off the repo (`keytool -genkeypair -v -keystore
  kept-release.jks -alias kept -keyalg RSA -keysize 4096 -validity 10000`) and back it up. Losing
  it means never being able to update the app.
- Fill `keystore.properties` from `keystore.properties.example`, or set `KEPT_KEYSTORE_FILE`,
  `KEPT_KEYSTORE_PASSWORD`, `KEPT_KEY_ALIAS`, `KEPT_KEY_PASSWORD` on the release machine.
- Enrol in **Play App Signing** (the default) so Google holds the app signing key and the keystore
  above is only the upload key.
- **Register every signing certificate for Google sign-in.** Google returns an ID token only to an
  app whose signing certificate SHA-1 is an Android OAuth client in Google Cloud (project
  `gen-lang-client-0081131923` → Google Auth Platform → Clients), package `com.zenai.kept`, one
  client per SHA-1. That means every SHA-1 under Play Console → Protected with Play → App
  signing: the current app signing key (classical **and** post-quantum, while "Quantum-ready" is
  on), every row under "Previous app signing keys", and the upload key; plus the debug key for
  local builds. The page text hides the values; use each copy button. Check this again whenever
  the app signing key changes in Play. A missing one fails quietly: the account chooser opens,
  then KEPT says "Sign-in cancelled" (#296, 5 Dec 2026: only the classical key was registered).
- Upload an **App Bundle** (`./gradlew :app:bundleRelease`), not the APK.
- Bump `versionCode` for every upload; `versionName` for every user-visible release.

## 2. Permission declarations (Play Console → App content)

Each of these opens a declaration form that must be answered before a release can go to production.
Copy for each is below, and the reviewer reads it against the demo video.

| Permission | Declaration form | What to say |
| --- | --- | --- |
| `QUERY_ALL_PACKAGES` | "All files / broad package visibility" declaration | Core functionality: the lock is default-deny, so KEPT must enumerate every launchable app both to build the exceptions picker the user chooses from and to decide whether a foreground package is lockable. A `<queries>` intent filter would miss apps the user wants to exempt. No package list leaves the device. |
| `PACKAGE_USAGE_STATS` | Sensitive permission declaration (usage access) | Core functionality: KEPT reads only the package name of the app currently in the foreground, once a second while the lock window is open, to decide whether to show the lock screen. It never reads content inside another app and never uploads the package name. |
| `SYSTEM_ALERT_WINDOW` | Display-over-other-apps declaration | Required so the lock screen can be started from the foreground service while another app is in front; Android 10+ blocks background activity starts without it. The overlay only ever shows KEPT's own lock screen, which the user can always dismiss with "Break lock" or by finishing their habits. |
| `FOREGROUND_SERVICE_SPECIAL_USE` | Foreground service type declaration | Subtype string is already in the manifest: "Enforces a user-configured app lock by watching the foreground app until daily habits are done." No existing FGS type (location, media, dataSync, …) describes a user-configured app lock. The service runs only while the user's lock window is open and posts a visible notification. |

Also note: **no `AccessibilityService` is used** — worth saying explicitly in the declarations,
because app-lock apps are usually flagged for accessibility misuse.

**Checked for 2.1 (issue #185).** `AndroidManifest.xml` is unchanged since 2.0.1: weekly goals
and night lockdown add no permission, and both are enforced by the same foreground service and
lock screen. In the copy above, "lock window" now covers the night lockdown hours too, when the
user has switched night lockdown on (it is off by default).

**Checked for 2.2 (issue #247).** `git diff 00d9a59..62d4e51 -- app/src/main/AndroidManifest.xml` is
empty: the per-habit cadence, the promise screen and Your promises add no permission and no new
way to start the lock. The copy above still holds.

## 3. Demo video

Play requires a video for the sensitive-permission declarations. Record it before submitting:

- Unlisted YouTube link (Play will not accept a file upload).
- Show, in one take, with no cuts: onboarding and the permission grants → setting up a habit →
  opening a non-excepted app and the lock screen appearing → "Break lock" and the countdown →
  completing the habit and the app opening normally.
- Narrate or caption which permission each step needs, in English.
- Show the Settings screen including the "Send anonymous usage data" toggle.

## 4. Data safety form (Play Console → App content → Data safety)

Answers implied by the PostHog integration as it ships:

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all data encrypted in transit? | **Yes** (HTTPS to `us.i.posthog.com`) |
| Account creation methods | **OAuth** (optional Sign in with Google, #193). Not "my app does not allow users to create an account". |
| Delete account URL | `https://kepthabits.app/delete-account` (the web page from #196/#278; deletion by email within 7 days). In the app: Settings → Delete account (#195). |
| Can users delete some data without deleting their account? | **No.** Analytics carry no identifier tied to a person, so they cannot be looked up; collection can be switched off in Settings, and uninstalling removes all on-device data. |
| **App activity → App interactions** | Collected, **not** shared. Purpose: Analytics. **Optional** (the Settings toggle). Screen views and product events; no identifier tied to a person (see Device or other IDs below for the random per-install id). |
| **App info and performance → Crash logs** | Collected, **not** shared. Purpose: Analytics. **Optional** (same toggle). |
| **App info and performance → Diagnostics** | Collected, **not** shared. Purpose: Analytics. **Optional**. App version, Android SDK level, manufacturer. |
| App activity → *installed apps / app search* | **Not collected.** KEPT reads the foreground package and the launchable-app list on the device to enforce the lock, but no package name is ever attached to an event or transmitted — enforced by `AnalyticsPropertyNamesTest`. |
| **Device or other IDs** | **Collected**, not shared. Purpose: Analytics. **Optional** (same toggle). PostHog generates and persists a random per-install `$device_id` and sends it with every event, which Play counts as a device or other ID even though it is not an advertising or hardware ID. KEPT never calls `identify`, so it is never linked to a name, an email or any account, and it is regenerated on reinstall. Declaring it "not collected" because it is anonymous would be wrong: the question asks whether an identifier is transmitted, not whether it is linked to a person. |
| **Personal info → Name, Email address, User IDs** | **Collected**, not shared, not processed ephemerally. Purpose: Account management. **Optional** (sign-in can be skipped). Google sends the email, name and a unique account ID; they are stored in one Supabase profile row (processor, not a third-party share) until the user deletes the account. |
| Other personal info (address, phone, …) | **Not collected.** |
| Photos and videos | **Not collected.** Photo check-ins stay in app-private storage and are never uploaded. |
| Location, contacts, messages, files | **Not collected.** |
| Is the data collected processed ephemerally? | No (PostHog retains events). |
| Third parties with access | PostHog Inc. as processor (US Cloud). |

Session replay is **off**, so no screen recording is collected — do not tick anything that implies
it.

**Checked for 2.1 (issue #185).** No new data type. The only analytics change since 2.0.1 is
three screen names (`Weekly goals`, `Add weekly goal`, `Edit weekly goal` in `Screens.kt`),
which are App interactions, already declared. No event carries a goal's name, and no new SDK was
added.

**Checked for 2.2 (issue #247).** No new data type, event or property. `Screens.kt` lost two
screen names (`Habits`, `Weekly goals`) and gained one (`Your promises`), which are App
interactions, already declared. `habit_completed`, `habit_completion_undone` and `day_completed`
carry the same properties as in 2.1; no event carries a habit's or goal's name, and no SDK was
added.

**Checked for 2.3 (issue #197).** Sign in with Google (#193), the account in Settings (#194) and
account deletion (#195) add account data: the rows above for account creation, the delete account
URL and Personal info were changed in Play Console on 5 Dec 2026, before 2.3 (9) reached any track.
The privacy policy (repo and live) already covers account data, Supabase as processor, retention
and deletion. No other new data type: Rate KEPT (#270) uses Play's own review flow and sends KEPT
nothing.

## 5. Store listing and content

- Target audience: high school through ~30s (phone addiction / habit follow-through; not parental control). Answer the **Families / target audience** questionnaire honestly; if
  under-13 users are in scope, the Families policy and its extra requirements apply, so the
  intended answer is 13+.
- Content rating questionnaire (no violence, no user-generated content: nothing a user creates in
  KEPT leaves the device).
- Ads: **none**. Declare "no ads".
- App access (now "Sign in details"): **no part of the app is restricted**. Sign in with Google is optional and every screen works without it, so the reviewer needs no credentials.
- Screenshots (phone, at least 2; use `docs/play/screenshots/`), feature graphic
  (`docs/play/feature-graphic.png`), short and full description (`docs/growth/PLAY-LISTING.md`),
  app icon (`docs/play/icon-512.png`).

## 6. Before uploading

- `./gradlew :app:testDebugUnitTest` and `./gradlew :app:connectedDebugAndroidTest` green.
- `./gradlew :app:assembleRelease` green, then **install the minified release build on a device and
  walk every screen** — R8 stripping something only shows up at runtime.
- Confirm the release build actually reports to PostHog (the project token comes from `.env` /
  `POSTHOG_PROJECT_TOKEN` and is empty by default, which silently disables analytics).
- Confirm the privacy policy URL resolves.
- After the internal-testing upload, sign in with Google on a phone that installed KEPT from Play.
  Dev, QA and emulator builds are signed with the upload or debug key, never Play's, so only a
  Play-installed build proves the app signing certificates are registered (section 1).

## 7. Upload a release

These steps apply to every release. The owner does the Play Console steps; they need the upload
keystore and Play Console access, neither of which is in the repo. Each release's assets are
prepared in `docs/play/` on its release issue (2.2 was issue #247, 2.1 issue #185, 2.0.1 issue
#161).

1. Check `versionName` and `versionCode` in `app/build.gradle.kts` are the new release's, and
   that `versionCode` is higher than any code already uploaded to any track (for example 2.2 was
   `versionName = "2.2"`, `versionCode = 8`). Play accepts one bundle per `versionCode`.
2. Put `keystore.properties` (from `keystore.properties.example`) in the repository root, beside
   `settings.gradle.kts` (the build reads `rootProject.file("keystore.properties")`), and the
   machine's `.env` beside it (without it the bundle ships with analytics silently off, §6), then
   build the signed bundle: `./gradlew :app:bundleRelease`. The bundle is
   `app/build/outputs/bundle/release/app-release.aab`.
   - **Check the bundle is signed before uploading:**
     `jarsigner -verify app/build/outputs/bundle/release/app-release.aab` must print
     `jar verified.` Anything else (for example "jar is unsigned") means the build did not find
     the keys: fix `keystore.properties` (or the `KEPT_KEY*` environment variables), rebuild and
     check again. Play rejects an unsigned bundle.
   - A missing or misplaced `keystore.properties` builds an unsigned bundle **silently**. Gradle's
     "release signing is only partly configured" warning appears only when some keys are set,
     so no warning does not mean the bundle is signed; `jarsigner -verify` is the check.
3. Walk the minified build on a device first (§6). The standard walk, for every release:
   - onboarding end to end, once with **Sign in with Google** and once with **Skip**
   - the lock screen over another app
   - Break the lock
   - a kept day
   - Rate KEPT
   - Leave KEPT? with **Stay** and with **Leave**
   - Settings → Your promises
   - night lockdown
   - History
   - Settings → Delete account
   - an upgrade install: install the previous release's build (same signing key), add habits and
     goals, then install the new build over it and check the habits, goals and streak survive.
     If the release bumps the `KeptDatabase` version, this is also the migration check.

   Add whatever the release itself changes. For example, 2.2 also walked a habit set to some days
   a week, the promise screen, Home with a weekly goal, the weekly lock screen and the recap.
4. Play Console → Test and release → Internal testing → Create new release → upload the `.aab`.
   Paste the release notes from `docs/play/release-notes-<version>.md` (for example
   `release-notes-2.2.md`) into `<en-US>`. Internal testing comes first so the Play-installed
   sign-in check (§6) runs on the uploaded bytes.
5. Play Console → Grow users → Store presence → Main store listing:
   - Phone screenshots: delete the old ones and upload the eight in `docs/play/screenshots/`, in
     file-name order: `01-habits-first.png`, `02-pick-your-habits.png`, `03-today.png`,
     `04-apps-open.png`, `05-lock-screen.png`, `06-sprig-grows.png`, `07-break-the-lock.png`,
     `08-lock-window.png`. All eight were re-rendered for 2.3 (#306) and replace the 2.2 set;
     captions and order are in `docs/growth/PLAY-LISTING.md` "Graphics". Upload only the set the
     owner approved on #306.
   - Short and full description: paste from `docs/growth/PLAY-LISTING.md` once you approve it.
   - App icon (`docs/play/icon-512.png`) and feature graphic (`docs/play/feature-graphic.png`)
     are unchanged since 2.0.1; leave them unless the listing shows older ones.
6. Check whether the permission declarations (§2), the demo video (§3) and the data safety
   form (§4) need a change: they do when the release adds a permission or collects a new data
   type. For example, 2.2 needed none.
7. Save, send the changes for review, and roll the release out.
8. Production: promote the build that passed the walk and the Play-installed check. Do not upload
   a new bundle. In the internal (or closed) testing release, use **Promote release** →
   **Production**, or in Production → Create new release, add it from the library. The
   `versionCode` shown must be the one the walk ran on. Paste the same release notes.
   - Production → Countries/regions must list exactly **United States** and **India** (owner
     decision on #299, 7 Dec 2026). The first production release starts with no countries, so
     add them before rolling out, and check the list again on every later release.
   - Roll out to **100%** of users, with no staged rollout (owner decision on #299, 7 Dec 2026).
     Play offers a staged percentage at this step. A later release may use one, but only when
     the owner chooses it for that release. Without that decision, the rollout is 100%.
9. Record what shipped: a comment `Production build: <short SHA>, <versionName> (<versionCode>)`
   on the release issue, where the SHA is the commit the bundle was built from.
