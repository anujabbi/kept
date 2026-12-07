# kepthabits.app copy — draft for owner approval (#310, story #307)

Checked against `main` at e2e1c6a (7 Dec 2026, KEPT 2.3, versionCode 9).

Status: **draft, not approved.** The owner comments `/approve` on the PR when every word below is
right. Merging this file publishes nothing; #311 builds it into the `anujabbi/kept-site` repo.

## How to read this file

- Blocks run in page order, one heading per block of `kept-site/index.html` (as of `982a00d`).
- **Lines in `>` quotes are the site text.** #311 pastes them word for word. Everything else
  (sources, notes, markup hints) is for the owner and the builder, never for the page.
- Every block ends with a **Sources** line. Short names used there:
  - **PL** = `docs/growth/PLAY-LISTING.md`, with its line number.
  - Code paths are under `app/src/main/java/com/example/kept/` on `main`.
  - **PP** = `docs/privacy-policy.md`, with its line number.
- The audit row numbers (#1 to #51) are the planner's table on #307.
- The FAQ is drafted from `PLAY-LISTING.md`, because the in-app Help & FAQ (#272) is not built.
- `privacy-policy.html` and `delete-account.html` stay exactly as they are. No word changes there.
- Availability: Google Play in the **United States and India** only (owner decision on #299).
  The page makes no claim about other countries.

---

## Head (audit #1 to #6)

`<title>`:

> KEPT · Keep Every Promise Today

Meta description:

> Your apps stay locked until you've done the habits you promised yourself today. Then your phone is yours again. KEPT is free on Google Play.

`og:title`:

> KEPT · Keep Every Promise Today

`og:description`:

> Are you frustrated with doomscrolling? KEPT keeps your apps locked until today's habits are done. Free on Google Play.

`og:image` alt text (`og:image:alt`):

> KEPT: Habits first. Phone after. Sprig, a small purple sprout, under a dawn sky.

`og:url` and canonical:

> https://kepthabits.app/

Markup notes, not text: `og:type` stays `website`. Add `twitter:card` = `summary_large_image`.
`og:image` is the Play feature graphic (`docs/play/feature-graphic.png`, 1024 × 500), copied into
kept-site by #311.

*Sources: app name, PL line 15; "Habits first. Phone after.", PL line 31 and the feature graphic
(PL, Graphics); lock until habits are done, PL lines 37 to 42; free, `app/build.gradle.kts` has no
billing library, and the price is set in Play Console (see For the owner, question 4).*

## Nav (audit #8 to #10)

Link labels, in order:

> How it works · The lock · Sprig · Privacy · FAQ

Button (links to `https://play.google.com/store/apps/details?id=com.zenai.kept`):

> Get it on Google Play

*Sources: #304 Design step 1 (the Play URL and "Get it on Google Play").*

## Hero (audit #11 to #18)

Eyebrow:

> KEPT · Keep Every Promise Today

H1 (kept; "promises" stays the highlighted word):

> Your phone stays locked until you keep today's promises.

Lede, the problem and the promise:

> Are you frustrated with doomscrolling? I am. I'd pick up my phone to check one thing, and the feed would take the rest of the evening. So I built KEPT. My apps stay locked until I've done the things I promised myself today. Habits first. Phone after.

Call to action: the official "Get it on Google Play" badge, linking to the Play URL above. Badge
alt text:

> Get it on Google Play

Line under the badge (#304's hero line, replaces the old size and version line):

> Free on Google Play · Android 8.0+ · No account needed; sign-in is optional

Chips:

> Promises unlock the day

> Emergency calls always work

> Sign-in is optional

Streak badge on the phone (kept):

> 12 day streak

Hero image alt text (the #306 lock-screen shot, `02-lock-screen.png`; #311 checks the alt
against the approved shot):

> KEPT's lock screen: Instagram can wait. Today's habits are listed, ready to tick, with Phone and Break the lock at the bottom.

*Sources: lock until habits are done, PL lines 37 to 42; Android 8.0+, `app/build.gradle.kts`
`minSdk = 26`; sign-in optional, `core/domain/AccountCopy.kt` ("It's optional. Skip it and KEPT
works exactly the same.") and PP line 11; emergency calls, `core/domain/Allowlist.kt`
(`com.android.emergency`, the dialers) and the lock screen's "Phone" button,
`core/domain/LockLayout.kt`; lock-screen headline "{App} can wait.",
`core/domain/LockLayout.kt` `headline`; "Phone" and "Break the lock", `LockLayout.kt`
`PHONE`, `BREAK`; tick on the lock screen, PL line 40. "I'd pick up my phone … the rest of the
evening" is the owner's story; the owner confirms it is true or rewrites it.*

## How it works (audit #19 to #24)

Eyebrow:

> How it works

Heading (kept):

> Three setups. Then KEPT holds the line.

### Step 1 of 3

> Make today's promises

> Up to ten daily habits, in your own words. Tick each one off when it's done, or add a photo check-in when you want to be honest with yourself. KEPT never uploads the photo.

Chips:

> Exercise 30 min · Read 10 pages · Practice guitar · Study

### Step 2 of 3

> Choose when the lock runs

> From then until your habits are done, every app locks except the essentials (phone, messages, maps, camera, clock, contacts, settings) and the few exceptions you pick. Set a give-up time too: if the day gets away from you, your apps open then and the day is missed.

Chips (struck through = locked, green = open):

> Instagram (locked) · YouTube (locked) · Games (locked) · Phone (open) · Maps (open) · Spotify (open)

### Step 3 of 3

> Your apps open when they're done

> Finish them all and your apps open. Keep it up day after day and your streak grows, and so does Sprig.

Chips:

> Day 3 · Bud · Day 7 · Bloom · Day 30 · Grove

### Optional line under the steps (For the owner, question 3)

> Not every habit is daily. Make one weekly, from one to six days a week, and it locks your phone only on the day you can't skip. Want a lock at night too? Turn on night lockdown and your apps lock overnight, at the times you set.

*Sources: ten habits, `core/domain/Rules.kt` `HabitLimits.MAX_HABITS = 10` and PL line 34; tap
or photo, PL lines 40 to 41 and `core/ui/PhotoProof.kt` (photos saved under the app's private
`filesDir/proof`); essentials, PL line 38, `core/domain/Allowlist.kt` (dialers, messaging, Maps,
clock, contacts, settings) and `core/lock/AllowlistResolver.kt` (default camera and maps); give-up
time, PL line 42 and `core/domain/SettingsLayout.kt` `GIVE_UP`; apps open when done, PL line 42;
Bud 3, Bloom 7, Grove 30, `core/domain/Models.kt` `SprigForm`; weekly goals one to six days and
the can't-skip day, PL lines 46 to 52 and `core/domain/WeeklyGoalRules.kt`; night lockdown off by
default, PL lines 56 to 58 and `core/domain/NightLock.kt` (`enabled = false`).*

## The lock (audit #25 to #30)

### Lock-screen mock (the 2.3 lock screen)

Top line:

> 18:39

Headline and line:

> Instagram can wait.

> Finish your promised habits to unlock.

List heading and count:

> Today · 1 of 2

Habit rows (each with a tick box; the first is ticked):

> Exercise 30 min

> Read 10 pages

Buttons at the bottom:

> Phone · Break the lock

Mock alt text (`aria-label`):

> KEPT's lock screen, illustrated: Instagram can wait. One of two habits done.

### Copy

Eyebrow:

> The lock

Heading (kept):

> Hard enough to work. Honest enough to trust.

Lede (kept):

> Not another Ignore Limit. Not a cage you uninstall at 11pm. A lock tied to promises you already made.

Bullets (bold lead, then the line):

> **Default-deny.** Every app locks except the essentials and the few exceptions you name.

> **Escape, at a cost.** Breaking the lock means a 60-second wait, then your apps open for 15, 30 or 60 minutes. Sprig wilts until tomorrow, and you get three breaks in any seven days. A fourth writes the day off, and your shield can't save it.

> **Calls never blocked.** Phone, messages, maps, camera, clock, contacts and settings stay open, and emergency calls always go through.

> **Cheating is visible.** Turn off KEPT's permissions and the day won't count toward your streak.

*Sources: headline, line, count and buttons, `core/domain/LockLayout.kt` (`headline`,
`LINE_LOCKED`, `count`, `PHONE`, `BREAK`), `core/domain/HomeLayout.kt` `count` ("1 of 2") and
`feature/lock/LockScreen.kt` ("Today"); 60 seconds, `core/domain/BreakLayout.kt`
`BREAK_COUNTDOWN_SECONDS = 60`; 15, 30 or 60, `core/domain/SettingsLayout.kt` `BREAK_LENGTHS`;
three in any seven days and the fourth, `core/domain/Rules.kt` `BreakCap` and `BreakLayout.kt`
(`LAST_RESORT`, written off, "your shield can't save it"); wilts until tomorrow, `BreakLayout.kt`
and PL line 73; essentials, as in How it works; unprotected days don't count, `core/domain/Rules.kt`
`StreakRules.DayOutcome.counts`.*

## Sprig (audit #31 to #35)

Eyebrow:

> Meet Sprig

Heading:

> Seven forms. Earned, never bought.

Lede:

> Keep your streak and Sprig grows, from a tiny sprout to Celestial at day 100. Miss a day without your shield and the streak starts over. Every form you reach stays in your collection.

Form cards (name, then the streak day it arrives):

> Sprig · Day 0

> Bud · Day 3

> Bloom · Day 7

> Thicket · Day 14

> Grove · Day 30

> Ancient · Day 60

> Celestial · Day 100

Notes (bold title, then the line):

> **A recap every night.** Each night KEPT closes the day and shows how it went: kept, saved by your shield, slipped, or written off.

> **One shield a week.** It saves your streak on one missed day. It refills every Monday.

> **Wilt.** Break the lock and Sprig wilts until tomorrow.

*Sources: seven forms and their days, `core/domain/Models.kt` `SprigForm` (Sprig 0, Bud 3, Bloom 7,
Thicket 14, Grove 30, Ancient 60, Celestial 100) and PL line 64; collection, PL line 64 and
`core/domain/CollectionLayout.kt`; streak reset without a shield, `core/domain/Rules.kt`
`StreakRules.apply`; nightly recap, PL line 66 and `core/domain/RecapLayout.kt`; shield refills
when the ISO week changes (Monday), `Rules.kt` `StreakRules.refillShield`; wilt,
`core/domain/BreakLayout.kt`. "Day 0" is the starting form (`streakThreshold = 0`); the owner may
prefer "Start".*

## Privacy (new; audit #37)

Eyebrow:

> Privacy

Heading:

> Your habits stay on your phone.

Lede (must match #303):

> No account needed. Sign in with Google only if you want to; KEPT then stores just your email, name and an account ID.

Points:

> **Sign-in is optional.** Skip it and KEPT works exactly the same. If you sign in, KEPT stores your email, your name and an account ID. Nothing else.

> **Your habits are yours.** Your habit names, your check-in history and your photos are stored only on your phone. They are never uploaded.

> **Usage data you can turn off.** Anonymous usage data helps me improve KEPT: counts like how many habits you have, that one was ticked, and how long your streak is. It never includes your name, your email, a habit's name or which apps you use. It's on until you turn it off in Settings.

> **Delete your account any time.** In the app, go to Settings → Delete account. Without the app, follow the steps at kepthabits.app/delete-account.

Links:

> Privacy policy (→ `/privacy-policy.html`) · Delete your account (→ `/delete-account`)

*Sources: optional-account lede, the #303 wording from PR #313, chosen by the owner on #310
(7 Dec 2026); "Skip it and KEPT works exactly the same.",
`core/domain/AccountCopy.kt` `STEP_LINE`; email, name and account ID, PP lines 14 to 15 and 25
and `core/data/account/SupabaseAccountRepository.kt` (email and display name); habits, check-ins,
photos and check-in history stored only on the phone, PP lines 44 to 56 and `core/ui/PhotoProof.kt`; the streak is **not** claimed to stay on the phone, because usage data sends it (`core/data/RolloverRunner.kt` lines 150 to 155, the `rollover` event's `streak`; `core/analytics/AnalyticsInitializer.kt` lines 45 to 50 register `habit_count` and `streak` on every event; `core/data/HabitActions.kt` line 59 sends `habit_completed` on each tick, never the title), PP lines 71 to 95;
usage data, `core/domain/SettingsLayout.kt` `ANALYTICS` and `ANALYTICS_HINT` ("No name, no email,
never which apps you use."), `core/data/prefs/KeptPreferences.kt` (on by default, can be turned
off) and PL line 79; Delete account, `AccountCopy.kt` `DELETE` and PP lines 33 to 37.*

## FAQ (new; audit #39)

Drafted from `PLAY-LISTING.md`, because the in-app Help & FAQ (#272) is not built yet. When #272
ships, its answers replace these.

Eyebrow:

> FAQ

Heading:

> Questions people ask

**Q1**

> Do I need an account?

> No. KEPT works fully without one. Signing in with Google is optional; it stores your email, your name and an account ID. Either way, your habit names, check-in history and photos stay on your phone.

**Q2**

> What still works while my apps are locked?

> The essentials: phone, messages, maps, camera, clock, contacts and settings, plus the few exceptions you choose. Emergency calls always go through.

**Q3**

> What if I really need my phone?

> Break the lock. After a 60-second wait your apps open for 15, 30 or 60 minutes. It costs something: Sprig wilts until tomorrow, and you get three breaks in any seven days. A fourth writes the day off.

**Q4**

> Can KEPT see what I do in my apps?

> No. Usage access only lets KEPT see which app is in front, so it can lock it. It never reads what's inside your apps. Display over other apps lets the lock screen show on top. KEPT uses these only to run the lock.

**Q5**

> Is KEPT a parental-control app?

> No. You set it up for yourself, with promises you made to yourself.

**Q6**

> Where can I get KEPT?

> On Google Play, in the United States and India, for phones running Android 8.0 or newer.

*Sources: Q1, as in Privacy (habit names, check-in history and photos only, not the streak); Q2, PL line 38 and `core/domain/Allowlist.kt`; Q3, PL lines 71 to 74,
`core/domain/BreakLayout.kt`, `core/domain/Rules.kt` `BreakCap`; Q4, PL lines 82 to 86 and
`app/src/main/AndroidManifest.xml` (`PACKAGE_USAGE_STATS`, `SYSTEM_ALERT_WINDOW`); Q5, PL line 80;
Q6, owner decision on #299 and #303 (US and India), `app/build.gradle.kts` `minSdk = 26`.*

## Closing call to action (audit #40 to #44)

Heading (kept):

> Start keeping every promise today.

Lede:

> Pick your habits. Choose when the lock runs. Then let KEPT hold the line until they're done.

Call to action: the official "Get it on Google Play" badge (alt text "Get it on Google Play"),
linking to the Play URL.

Line under the badge:

> Free on Google Play · Android 8.0+

Links:

> Privacy policy · Delete your account · Source on GitHub

"Source on GitHub" stays only if the owner says so (For the owner, question 1).

*Sources: as in Hero and How it works.*

## Footer (audit #46)

Left:

> KEPT · Keep Every Promise Today

Right (replaces the old line; "Private by default" is dropped because anonymous usage data is on
until you turn it off):

> Android 8.0+ · No account needed · No ads

*Sources: no account needed, #304 Design step 2 and #303; no ads, PL line 77 and "Other listing
fields" ("Ads: none"); usage data on by default, `core/data/prefs/KeptPreferences.kt`.*

---

## Removed

Every block the #307 audit marks "remove", plus the words they carried. None of these appear in the
site text above.

- Nav "Buddy" link (audit #9).
- Nav, hero and closing "Download the beta" buttons, and the APK link (audit #10, #14, #42).
- Hero meta "Android 8.0+ · 18 MB · v0.1.0" (audit #14).
- Hero and bottom "Not on Android yet?" forms with "Notify me", "One email when KEPT reaches your
  phone", "Sign-ups open soon … request access on GitHub", "You're on the list", and the waitlist
  script (audit #15, #45).
- Hero chip "Nothing leaves your phone" (audit #17; false since optional sign-in).
- Step 1 "1–4 daily habits. Timer, tap-done, or photo proof." and the "Sleep by 11" chip (audit #20, #21).
- Lock-screen mock "12 minutes left to go", "18/30", "Resume timer", "Emergency call" (audit #25).
- "Eight forms" heading and the "Duo · Pair · 7" card (audit #31, #32).
- "Weekly looks" note (audit #33).
- "A buddy cheer revives early." (audit #35).
- The whole Buddy section: Maya, trade codes, nudge and cheer, pair streak, Duo (audit #36).
- Closing "Free Android beta." and "sideload, not yet on Google Play", and the sideload how-to
  (audit #41, #42).
- Footer "No accounts" and "Private by default" (audit #46).
- Meta and OG "Android beta" wording (audit #2, #4).

Not removed here: the `kept-0.1.0-beta.apk` file itself stays in kept-site unless the owner
answers question 2 with "delete".

## For the owner

Answer each on the PR; the recommendation is what #311 builds if you agree.

1. **Keep the "Source on GitHub" link?** #160 says the kept repo may become private.
   *Recommendation: drop it.* A private repo makes it a 404, and the page doesn't need it to
   convince anyone. Add it back if the repo stays public.
   Answered (owner, 7 Dec 2026): drop it.
2. **Delete the old 18 MB v0.1.0 download file from kept-site, or only unlink it?** Deleting makes
   the old URL return 404. *Recommendation: delete it.* Nothing on the new page links to it, and
   anyone holding the old link should get the Play listing, not a build from October.
   Answered (owner, 7 Dec 2026): delete it.
3. **Add the weekly goals and night lockdown line to How it works** (the "Optional line under the
   steps" above), or leave them to the Play listing? *Recommendation: add it.* It's one short
   paragraph, and both are reasons to install that the three steps don't cover.
   Answered (owner, 7 Dec 2026): add it.
4. **Is KEPT free on Play?** The copy says "Free on Google Play" in four places. The app has no
   billing code, but the price is set in Play Console. *Recommendation: keep "Free" if the
   Console price is free; otherwise remove the word everywhere.*
   Answered (owner, 7 Dec 2026): keep "Free"; confirm the Console price is Free before #311 publishes.
5. **Your story in the hero lede.** "I'd pick up my phone to check one thing, and the feed would
   take the rest of the evening" is my guess at your story. *Recommendation: rewrite it in your
   own words, or cut that sentence and keep "Are you frustrated with doomscrolling? I am. So I
   built KEPT."*
   Answered (owner, 7 Dec 2026): keep it as drafted.
