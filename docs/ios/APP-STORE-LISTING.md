# App Store listing: draft for the owner to approve

Status: **draft, not approved, not submitted.** Adapted on 2026-12-01 from
`docs/growth/PLAY-LISTING.md` (the 2.2 text), with every line that describes how the lock works
rewritten for what the iPhone app does. Nothing here is live: the App Store Connect record does
not exist yet (prerequisite 16). Re-check each claim against the build before pasting.

Refreshed 2026-12-10 against the 2.3 Play text (issue #303): what an account stores, and what
stays on the phone. The iPhone build sends the same anonymous usage data as Android (`streak` on
`rollover` in `RolloverRunner.swift`, `habit_count` on `habit_completed` in `HabitActions.swift`),
so the same two lines were wrong here.

## Name (max 30)

KEPT: Keep Every Promise Today

On the Home Screen the app is called **KEPT**.

## Subtitle (max 30)

Habits first. Phone after.

## Promotional text (max 170, can change without review)

Your apps stay locked until today's habits are done. Weekly goals, night lockdown, and Sprig, a
small companion that grows with every promise you keep.

## Description (max 4000)

Willpower loses to an infinite feed. KEPT changes the deal: your phone stays locked until you keep
the promises you made to yourself today. Habits first. Phone after.

HOW IT WORKS
• Make up to ten daily promises to yourself: read, work out, study, practice guitar, whatever
  matters to you. Each one is a sentence, like "I will exercise for 30 minutes, 4 days a week."
  Pick from the lists or write your own.
• Choose when the lock runs. From then until your habits are done, your apps are locked, except
  the few exceptions you choose. Phone calls always work.
• Open a locked app and KEPT's screen stands in front of it. Tap through to KEPT and tick your
  habits off. A habit can ask for a photo check-in when you want to be honest with yourself; KEPT
  never uploads the photo.
• Finish them all and your apps open. Not done by the give-up time you set? Apps open and the day
  is missed.

WEEKLY GOALS, FOR WHAT ISN'T DAILY
• Any habit can be every day or some days a week, from one to six, with an amount per session.
  Up to three more can be weekly, on top of the ten daily ones.
• Change your mind in Settings → Your promises, one list for all of them: switch a habit
  between every day and weekly, and this week's progress comes along.
• The week runs Sunday to Saturday. Log a session on any day; a card on Home shows the week.
• Your phone locks for a weekly goal only on the day you can no longer skip. Log that day's
  session and your apps open.
• Miss a day you couldn't skip and the streak breaks, unless your weekly shield covers it.

NIGHT LOCKDOWN
• Turn on night lockdown and your apps lock overnight, between the times you set (one to
  twelve hours).
• It is off until you turn it on, at setup or in Settings.

SPRIG GROWS WITH YOU
• Sprig, your little companion, lives on Home. Tap it, pet it, and watch the sky brighten with
  every habit you tick.
• Keep your promise and Sprig celebrates with you. Keep your streak and Sprig grows through
  seven forms, from Sprig to Celestial at day 100. Every form you reach stays in your collection,
  ready to share.
• Each night KEPT closes the day, and a recap shows how it went: kept, saved by your shield,
  slipped, or written off.
• One shield a week saves your streak on a missed day.

REAL LIFE HAPPENS
• Need your phone? Break the lock: a 60-second wait, then your apps open for 15, 30 or 60
  minutes (your choice in Settings).
• It costs something. Sprig wilts until tomorrow, and you get three breaks in any seven days.
  A fourth writes the day off, and the shield can't save it.

BUILT FOR YOU, NOT FOR SOMEONE WATCHING YOU
• No account needed. Sign in with Apple or Google only if you want to; KEPT then stores just
  your email, name and an account ID. No ads.
• Your habit names, check-ins and photos stay on your phone. KEPT never uploads them.
• Anonymous usage data helps improve KEPT; turn it off any time in Settings.
• Not a parental-control app. You set it up for yourself.

SCREEN TIME ACCESS, EXPLAINED
KEPT uses Apple's Screen Time to lock your apps. You approve it once, for yourself. KEPT cannot
see which apps you have or what you do in them; Apple shows it only the exceptions you pick.

Privacy policy: https://kepthabits.app/privacy-policy.html

## Keywords (max 100, comma separated, no spaces needed)

habit,tracker,app lock,screen time,focus,streak,routine,block apps,discipline,self control,goals

## Other fields

- **Category:** Productivity. Secondary: Health & Fitness.
- **Age rating:** 4+. In App Store Connect's questionnaire every answer is "None" or "No",
  "Health or Wellness Topics" included, and Apple computes 4+. The owner chose on 2026-12-10 to
  show that and not raise it to Play's 13+.
- **Price:** free. No in-app purchases.
- **Sign-in required:** no. Review can use the app without an account.
- **Version:** 1.0 (owner decision, 2026-12-01).

## App privacy answers (the "nutrition label")

| Data | Collected | Linked to the user | Used for tracking | Purpose |
|---|---|---|---|---|
| Name, email address | Only if the user signs in | Yes | No | App functionality (the account) |
| User ID (the account's ID) | Only if the user signs in | Yes | No | App functionality (the account) |
| Product interaction (which screens and actions; with them the streak length and the number of habits, never their names) | Yes, unless switched off in Settings | No | No | Analytics |
| Crash data | Yes, unless switched off in Settings | No | No | Analytics |
| Photos (photo check-ins) | **Not collected**: they never leave the phone | | | |
| Habit names, check-ins, lock times, which apps are excepted | **Not collected** | | | |

No data is used to track the user, and none is shared with third parties for advertising.

## Notes for App Review

KEPT is a self-control app. A person sets it up for themself to keep their own apps locked until
their daily habits are ticked off. It is not parental control and manages no other person's
device.

**Why it uses Family Controls.** The lock is the product. KEPT requests
`AuthorizationCenter.requestAuthorization(for: .individual)`, so the person approves it for their
own device with Face ID or their passcode. It then uses:
- **ManagedSettings** to shield all app categories except the exceptions the person picked, while
  the lock holds, and to clear the shields the moment the habits are done.
- **DeviceActivity** (a monitor extension) to start and end the lock at the times the person set,
  with the app closed.
- **FamilyActivityPicker** for the person to choose their exceptions. KEPT stores only the opaque
  tokens the picker returns and never learns which apps they are.
- A **shield configuration** and **shield action** extension to show KEPT's own message on the
  shield and a button that leads back to KEPT.

**How to see it work.**
1. Open KEPT. Go through setup: pick a habit, keep the suggested lock window or set "Lock apps
   from" to a time already past, and allow Screen Time access when asked.
2. Leave KEPT and open any other app. Apple's shield appears with KEPT's text.
3. Tap "Open KEPT", then the notification, and tick the habit. The shields lift at once.
4. To see the escape hatch instead: on KEPT's locked screen choose "Break the lock" and wait 60
   seconds.

**Account.** Signing in is optional and only gives the account a name and email. Settings →
Account → Delete account removes it. No demo account is needed.

**Notifications** are reminders about today's habits and the nightly recap. No remote push.

## Do not claim on iPhone

- "Messages, maps, camera, clock, contacts and settings always work." Android exempts those by
  name. On iPhone only what Apple never shields (Phone, Settings) is guaranteed; anything else is
  open only if the person adds it as an exception.
- "Tick habits right on the lock screen." The lock screen is Apple's shield; ticking happens in
  KEPT, one tap away.
- "Open the app you were heading to." iPhone cannot launch it for you.
- A permanent lock notification, or "restarts itself if the system stops it". iPhone needs neither.
- That the streak, or nothing at all, leaves the phone. Anonymous usage data sends the streak
  length and habit count unless it is turned off in Settings.
- No account at all. Sign-in is optional; an account stores an email, a name and an account ID.

## Screenshots

Status: **drafts for the owner to review** (issue #329), made on 2026-12-10 from `main` at
0370ca8. If a later change touches one of the eight screens, render that scene again.

All in `docs/ios/app-store/screenshots/`: eight 1320 × 2868 PNGs in `6.9/` for the 6.9" slot and
the same eight at 1284 × 2778 in `6.5/` for the 6.5" slot (24-bit, no alpha). They are the real
iPhone screens, drawn by the render harness at each iPhone's own size (440 × 956 pt and
428 × 926 pt at 3x, with that iPhone's status bar and home indicator insets) and framed with
`scripts/app-store-screenshots.swift`, which is the Play frame scaled to these sizes and records
how to render them again. The status bar and the home indicator themselves are not drawn, as on
the Play set.

Same order, scenes and captions as Play (`docs/growth/PLAY-LISTING.md`, "Graphics").
`docs/ios/app-store/contact-sheet.png` lays each one beside its Play twin. Captions are drafts:
change them in the PR or ask for a re-render.

1. `01-habits-first.png` — "Less doomscrolling. / More habits kept." (onboarding welcome; the
   owner's caption on #306)
2. `02-pick-your-habits.png` — "Pick your habits" (the promise page: "I will exercise for 30
   minutes, 4 days a week.")
3. `03-today.png` — "Tick off today's / promises as you go" (Home: one to go, a weekly Swim goal)
4. `04-apps-open.png` — "All done? / Your apps open." (KEPT's Locked screen after the last habit:
   "Apps are open.", with "Done")
5. `05-lock-screen.png` — "Apps locked till your / habits are done." (KEPT's Locked screen, 1 of 2
   done: "Your apps can wait.")
6. `06-sprig-grows.png` — "Keep your streak, / watch Sprig grow" (the Sprig tab at day 12, Bloom)
7. `07-break-the-lock.png` — "Breaking the lock / costs something" (Break the lock, 1:00, 2 of 3
   breaks left)
8. `08-lock-window.png` — "Set your App / lock times" (onboarding lock window, 7:00 am to
   9:00 pm)

**What differs from Play.** Scenes 4 and 5 on Play are Android's lock screen standing over Chrome.
On iPhone the thing that covers a locked app is Apple's shield, which neither the render harness
nor the Simulator can draw. Both scenes show KEPT's own Locked screen instead (`LockedScreen`, the
page the shield's "Open KEPT" leads to): it names no app, has no Phone button, and its open face
ends in "Done", not "Open Chrome". Every other scene is the same screen as on Play, in the
iPhone's wording.

**Captions against "Do not claim on iPhone".** All eight pass as they stand: none says habits are
ticked on the lock screen (scene 3 is Home, and scene 5's rows are inside KEPT), none names an app
that always works, and none says KEPT opens the app you were heading to. An earlier draft of this
section retitled the lock scene "Your apps wait behind KEPT's screen" to go with a picture of the
shield; with the Locked screen in the picture, Play's caption is the true one, so it is kept.

**For the owner.**
- **Scene 5 would be better as a capture from a real iPhone**: the shield over a locked app, with
  KEPT's text and the "Open KEPT" button, is what a person meets first and the one thing these
  eight never show. It needs a signed build on a phone. A capture from a 6.9" iPhone
  (1320 × 2868) frames at both sizes:
  `swift scripts/app-store-screenshots.swift CAPTURE.png OUT.png --caption "…" --bg dawn --size 6.9`.
  "Your apps wait / behind KEPT's screen" then fits it. Scene 4 can stay as it is: once the habits
  are done there is no shield left to show.
- **Scene 8 shows the app's own line "everything but the essentials locks"**
  (`OnboardingLayout.swift`, lifted from Android). On iPhone the only apps sure to stay open are
  Phone and Settings, plus the exceptions the person picks. The caption claims nothing, but if
  that line is reworded for iPhone, render this scene again.
- No status bar is drawn on these eight. A real capture for scene 5 will carry the phone's own
  (the time, the battery), so the set would then mix the two.
