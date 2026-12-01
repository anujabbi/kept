# KEPT Android → iOS: UI, motion and Sprig inventory

Compiled 2026-11-30 from `main` (79bc543). Paths are relative to `app/src/main/java/com/example/kept/`.
**Where the code and the Daybreak spec (`docs/superpowers/specs/2026-11-21-daybreak-redesign.md`) disagree,
the code is the truth:**
- onboarding has 8 screens, including Google sign-in;
- the shutdown step uses 2 sliders;
- Home always uses the compact sky with a 150pt Sprig;
- habit add/edit is a fill-in-the-blanks "promise sentence" (`PromisePage`);
- weekly goals, night lockdown and sign-in are live;
- the Sprig hop rises 12 units (not 14) and the tickle is 5° (not 7°).

Design source: `docs/design/daybreak/` has 29 artboards plus `SprigA.dc.html`, on a 390×844 frame where 1px = 1pt.
Screenshot goldens for every screen are in `app/src/test/screenshots/` (316 PNGs), plus `verification/*.png`.
dp/sp map 1:1 to pt.

---

## 0. Shell and navigation (`feature/app/KeptApp.kt`, `AppViewModel.kt`, `MainActivity.kt`)

- The start destination is `onboarding` until onboarding is done, then `home`.
- On resume (once onboarded): run rollover, (re)apply the lock, schedule everything.

| Route | Screen | Reached from |
|---|---|---|
| onboarding | OnboardingScreen | first run; Done → home (pops onboarding) |
| home | Home (tab "Today") | tab; start |
| gallery | Collection (tab "Sprig") | tab; Recap "See my Sprigs" |
| settings | Settings (tab "Settings") | tab; notification route |
| recap/{date} | Recap | Home, automatically when `pendingRecapDate` is set; History row |
| exceptions | Exceptions | Settings |
| promises | "Your promises" | Settings; Home "Add your first habit" |
| habits/add, habits/edit/{id} | PromisePage | Promises |
| weekly-goals/add, weekly-goals/edit/{id} | PromisePage / WeeklyGoalEdit | Home "Add a weekly goal"; Promises |
| permissions | Permissions | Settings; Home "Lock is off" → Fix |
| history | History | Settings |
| reveal/{galleryId} | Sprig evolves | Home, automatically when there is an unseen unlock (wins over the recap) |

- The tab bar shows only on the 3 tab routes and fades in and out. Each tab keeps its own back stack. Double taps are guarded.
- Notification deep links: `recap` → home, then the recap opens automatically; `settings`; otherwise home.
- `CelebrationHost` (the Promise-kept moment) overlays everything except onboarding.
- The Android `LockActivity` (lock, break and moment as one separate activity) has **no iOS equivalent**. See IOS-PLAN.md, "Lock on iPhone".

---

## 1. Design tokens

### Colour (`core/ui/Tokens.kt`), light mode only

- `DaybreakColors`: 27 spec tokens plus these extras:
  - placeholder `#9A95B3`, purpleInk `#3A2FA0`, dangerInk `#6E1C1C`, greenText `#1F4D33`, greenInk `#14532D`;
  - amberInk `#5C3A00`, amberLabel `#8A4B00`, lateRow `#F6F2EC`, missedDay `#E6E2EE`, skyTextLight `#FFF4E4`;
  - waitingInk `#6E6A88`, bubbleShadow `#1F1E1B3C`, tideInk `#2A3A5C`, tidePill `#1F4F8A`, openTint `#EAF5EE`, openInk `#1F6B3F`;
  - requiredRing `#F5D9A8`, shieldTile `#E3EEFB`, lateTint `#FBE6CC`, lateRing `#D9A441`, weekRing `#E0D6C8`.
  - Read the spec tokens straight from Tokens.kt.
- `Sky`:
  - night `#2B2760`, gold `#FFC23D`, dawn `#FFD0A6`, overcast `#CFCBDD`, tide `#BFD9F2`, lilac `#ECE9FF`;
  - lockGround `#1B1842`, recapLockOff `#DCD6EA`, recapTooLate `#E9C3B0`.
- `progressRamp` (Home, 7 colours): `#2B2760 #3E3478 #6E5590 #B57F98 #E9A99A #FFD0A6 #FFC23D`.
- `lockRamp` (5 colours): `#2B2760 #332D6C #3E3478 #4A3E86 #5A4A9A`.
- `LockPalette`: soft `#D8D3F5`, rule `#2E2A5E`, rowLine `#4A4590`, ring `#A9A3DC`, rowDone `#3E3895`,
  rowDoneLine `#8B7CF6`, chip white@12%, dash `#7D77B8`.

### Sky ramp logic (`core/ui/SkyRamp.kt`)
- index = (2·steps·done + total) / (2·total), rounding half up.
- Home text is light while index < 3. Lock text is light until everything is done.
- Status-bar content is light when luminance < 0.2.

### Window
- Background `#FFF9F1`. Edge to edge.

### Type (`core/ui/Theme.kt`)
Bricolage Grotesque uses the 14pt optical cut for Medium/SemiBold/Bold/ExtraBold, and the Display ExtraBold 40pt cut for display styles.

| Role | Font | Size/line | Weight | Tracking |
|---|---|---|---|---|
| display | Display | 52/49.92 | 800 | −0.03em |
| headline | Display | 40/40 | 800 | −0.02em |
| pageTitle | Display | 34/34.68 | 800 | −0.02em |
| section | Text | 18/24 | 700 | |
| rowTitle | Text | 16/21 | 700 | |
| body | Text | 15/21 | 500 | |
| bodySmall | Text | 14/19.6 | 500 | |
| caption | Text | 13/18 | 500 | |
| smallLabel | Text | 12/16 | 700 | |
| button | Text | 17/22 | 700 | |
| tab | Text | 13/16 | 700 | |
| timer | Display | 84/84 | 800 | −0.03em, tabular numbers |

- `BigTimeStyle` is 44/48 Display, tabular numbers.
- `fitLongestWord` (`TextFit.kt`) binary-searches a scale between 0.35 and 1 so that no word breaks. Nearly every headline uses it.

### Shapes and sizes
| Element | Radius | Other |
|---|---|---|
| Compact habit row | 18 | 56 tall, 28 dot |
| Roomy habit row | 22 | 68 tall, 34 dot |
| Banner | 20 | |
| Add row | 20 | 64 tall, dashed 2pt ring (6 dash / 5 gap) |
| Group card | 22 | 1.5pt lineSoft |
| Promise card | 20 | |
| Recap card | 24 | |
| Icon tile | 14 | 40 |
| Pill | 15–16 | |
| Button | capsule | 56 min height |
| Switch | | 48×28 track, 22 knob, knob offset 3→23 |
| Chip | | 36 tall |
| Tab bar | | 74 tall, 1.5pt top rule |
| Step progress segments | 3 | 6 tall, 6 gap |
| Footer | | rule on top, padding 12/20/28 |

### Hill (`core/ui/SkyScaffold.kt`)
- Overhang 60, seam overlap 4, RISE 52.
- Path: an elliptic arc from 180°, sweep 180°, on the rect (−60, crest, w+60, crest+96), filled to the bottom.
- Draw order: sky, then sky content (Sprig sits under the hill), then the hill in the ground colour, then the page.
- Sky and ground colours animate over 700ms.

### Components
- **Buttons** (`core/ui/Components.kt`):
  - PrimaryButton: ink fill, cream text, disabled `#B9B4CC`, optional 18pt icon.
  - SecondaryButton: 2pt ink outline.
  - QuietButton: 48 min height, muted.
- **Parts** (`core/ui/Parts.kt`):
  - Banners: LockOff, FirstLanding, TooLate.
  - `DaybreakHabitRow`: states ToDo / Done / DoneLate; roomy, night and photo variants. Tap ticks; long-press on a done row undoes.
  - AddFirstHabitRow / AddRow, KeptSwitch (200ms), KeptChip, KeptTabBar (Today / Sprig / Settings, 24pt icons).
- **Groups** (`core/ui/Groups.kt`): RowGroup, ValueRow (56 min), SwitchRow.
- **StepPage** (`core/ui/StepPage.kt`): PageHeader with progress or back, 48pt back button, StepProgress, PageTitle (34/800), StepFooter.
- **Other:** `core/ui/PromiseCards.kt` (PromiseCard, CadenceChip, DashedAddRow), `core/ui/TimeSlider.kt`
  (6pt track, 30pt thumb: white with a 2pt purple ring and purple centre), `core/ui/GoogleSignIn.kt` (the G mark).
- **Icons:** `core/ui/DaybreakIcons.kt` has about 25 SVG-path icons on a 24-unit grid. Port the paths verbatim.
  - Stroke: Today, Sprig, Settings, Warning, Clock, Plus, Check, Camera, Flame, Shield, Phone, Lock, Back, Close, Chevron, Search.
  - Habit icons: run, book, music, study, tidy, sleep, write, water, gym.
  - Duotone: Growth, Padlock, ShieldDuo, Wilt, StreakFlame, Ticket.

---

## 2. Motion, haptics, sound

- **Reduce motion:** tweens snap; intros show their end state, with no petals and no ring.
- **Standard timings:** `Motion.SKY_MS` = 700 (FastOutSlowIn). `RISE_MS` = 800 with easing cubic-bezier(0.3, 1.5, 0.5, 1).
- **Haptics:**
  - Habit ticked: CONFIRM → iOS `.success` or a light impact.
  - Sprig hop: CLOCK_TICK → `.selection`.
  - Celebrate buzz `[0, 18, 60, 34]` → a double light impact.
  - Unticking has no haptic.
- **Sound:** none.

| Where | What | Spec | File |
|---|---|---|---|
| All skies | sky and ground colour | 700ms FastOutSlowIn | SkyScaffold.kt:74 |
| Home | Sprig top rises 34pt as done/total goes 0→1 | 800ms, rise easing | HomeScreen.kt:176, HomeLayout.kt:83 |
| Lock | colours; Sprig top 116 guarding → 80 open | 700 / 800ms | LockScreen.kt:142,159 |
| Switch | track and knob | 200ms | Parts.kt:362 |
| Onboarding | step slide ⅓ width; back reverses | spring | OnboardingScreen.kt:351 |
| Celebration overlay | fade | in 220 / out 260ms | CelebrationOverlay.kt:27 |
| Break | Sprig rises from +260 | 1000ms, delay 300, cubic(.3, 1.4, .5, 1) | BreakLockScreen.kt:84 |
| Break | bubble scale 0.3→1, alpha 0→1, origin bottom-right | 400ms, delay 1200, cubic(.3, 1.6, .5, 1) | BreakLockScreen.kt:89 |
| Break | Sprig saturation 1→0.25, plea alpha 1→0.35, linear in seconds left | 1000ms steps | BreakLayout.kt:42 |
| Recap (kept only) | bar grows | 1200ms, delay 900, cubic(.3, 1.3, .5, 1) | RecapLayout.kt:227 |
| Recap | knob pop 1→1.35→1 | 500ms, delay 2000, cubic(.3, 1.8, .5, 1) | RecapLayout.kt:231 |
| Moments | Sprig pop from y+120, scale 0.6, alpha 0 | 700ms, delay 150, cubic(.3, 1.6, .5, 1) | domain/Moments.kt:99 |
| Moments | ring scale 0.4→1.6, alpha 0.9→0, 6-unit stroke; 200 white@0.7 (Celebrate) or 220 gold@0.8 (Evolve) | 1400ms, delay 500, cubic(0, 0, .58, 1) | domain/Moments.kt:105 |
| PromisePage save | CHEER Sprig (220) rises y 240→40; page closes at 1500ms | 800ms rise easing | PromiseScreen.kt:104 |

**Petals** (`core/domain/PetalShower.kt`, `core/ui/Petals.kt`)
- Each petal is 10×16 with corner radii 8, 8, 8, 2 and starts at y −24.
- Colours cycle `#FF8FB0 #FFFFFF #8B7CF6 #2FA866 #FFF4C2`.
- Alpha ramps in over the first 10%. Easing cubic(.2, .6, .4, 1).

| Shower | Count | x position | Delay | Duration | Fall | Turn | Fade out from |
|---|---|---|---|---|---|---|---|
| Recap | 14 | 12 + (i·53) % 360 | (i·37 % 11)·100ms | 2600ms | 380 | 320° | 80% |
| Moments | 18 | 8 + (i·47) % 370 | (i·29 % 13)·100ms | 2800ms | 860 | 360° | 85% |

The recap clock runs to END = max(petals end, 2500). Every intro plays once per showing.

---

## 3. Sprig

**Files**
- `core/ui/sprig/`: SprigArt 287 lines, SprigMotion 179, SprigView 173, ShareCard 115.
- `core/domain/SprigLook.kt` and `Models.kt`.
- Reference: `docs/design/daybreak/SprigA.dc.html`.

**Drawing**
- Pure vector: SVG path strings plus circles, ovals and strokes, in a 120×120 unit box, scaled uniformly.
- Clip rect (−60, −80, 180, 120); only the bottom edge clips.
- Maps directly to SwiftUI `Canvas`. **Port the path strings verbatim** (`SprigArt.kt:73–104`):
  - BODY `M16 160 V84 C16 52 34 34 60 34 C86 34 104 52 104 84 V160 Z`.
  - Arms: 12-unit round strokes, pivots at (24, 90) and (96, 90).
  - STEM, LEAF_1, LEAF_2, CAPE, CAPE_EDGES, CARDIGAN, CARDIGAN_HEM, SCARF, SCARF_TAIL, SCARF_STRIPES.
  - Eyes: JOY / SHUT, or open r 5.2 with highlight r 1.7.
  - TEAR, BEARD, GLASSES_BRIDGE; mouths SMILE / OPEN / FROWN / FLAT; BROW_L/R.

**Colours**

| Part | Colour |
|---|---|
| Body | `#8B7CF6` |
| Arm | `#6B5BE0` |
| Ink | `#1E1B3C` |
| Stem | `#218A52` |
| Leaf | `#2FA866` |
| Leaf light | `#5CCB86` |
| Petal | `#FF8FB0` |
| Gold | `#FFD25E` |
| Blush | `#FF9EB5` |
| Tear | `#7CC4FF` |
| Cape | `#4A3E86` |
| Cape trim | `#FFC23D` |
| Cape stars | `#FFE9A8` |
| Cardigan / dark | `#FFB84D` / `#E0952A` |
| Scarf | `#FF6F61` |
| Beard | `#F1EEFF` |

**Draw order** (`SprigArt.kt:178–240`)
1. Cape and halo.
2. Arms.
3. Sprout, rotated about (60, 36).
4. Body.
5. Cardigan.
6. Scarf.
7. Crown.
8. Blush at (33, 81) and (87, 81), 6.5×4.2.
9. Eyes.
10. Beard and glasses (r 9 at x 45 and 75).
11. Mouth and brows.
12. "z z" when asleep.

**Sprout by stage**
- 0: a nub (r 3).
- 1: one leaf.
- 2: two leaves.
- 3: two leaves plus three pink petals and a gold centre.

**Filters:** silhouette (tint to ink at an alpha), wilted (saturation 0.2), break (saturation follows the countdown).

**Form → stage / outfit** (`SprigLook.kt`)

| Form | Stage | Outfit |
|---|---|---|
| Sprig | 0 | NONE |
| Bud | 1 | SCARF |
| Bloom | 3 | SWEATER |
| Thicket | 3 | BOTH |
| Grove | 3 | CROWN |
| Ancient | 3 | SAGE |
| Celestial | 3 | STAR |

**Pose:** lock screen → GUARD; wilted → DROOP; all done → CHEER; otherwise IDLE.

**Per-frame values** (`SprigMotion.kt:135–177`, t in seconds)
- Breath: sin(t·2)·0.012, or sin(t·1.1)·0.02 asleep.
- Hop: arc = sin((1−hop)·π); body y −12·arc; squash = sin((1−hop)·2π)·0.05·hop.
- Wobble: sin(t·22)·5°·tick.
- Cheer bounce: −|sin(t·5)|·4. Sad offset: +4 y. Sway: sin(t·2)·4.
- Lean = lx·3 + wobble. Body x = lx·2.5.
- Sprout angle = sin(t·1.4)·4 − lx·7 + wobble·1.5, plus 32 when sad or 18 when asleep.
- Eyes dx = lx·3.2, dy = ly·2.6.
- Blush alpha = 0.55 + pet·0.45.
- Tear phase (t·0.55) % 1, falling 16 units.
- "z" rises −((t·5) % 8).

| Pose | Left arm | Right arm |
|---|---|---|
| CHEER | 150 ± sin(t·10)·12 | mirrored |
| GUARD | 8 | 138 + sin(t·2)·4 |
| WAVE | sway | 140 + sin(t·8)·18 |
| DROOP | −6 | −6 |
| other | sway + arc·130 + pet·30 | mirrored |

**Interaction constants**

| Constant | Value |
|---|---|
| MAX_DT | 0.05 |
| FOLLOW_EASE | 9 |
| HOP_DECAY | 1.7/s |
| TICK_DECAY | 0.7/s |
| PET_EASE | 5 |
| Blink | 0.13s, every 2 + rand·3.5 s |
| TRIPLE_TAP | 450ms |
| PET_DRAG | 20px |
| SLEEP_AFTER | 12s |

- Follow target: tx = 2fx − 1, ty = 2fy − 1.1.

**SprigView**
- Animates only at ≥ 100pt, when not a silhouette, using one frame loop (`TimelineView(.animation)`). It pauses off screen.
- Press → hop + haptic; drag → follow / pet.
- VoiceOver: "Sprig, {form}, {mood}". Moods: happy, cheering, guarding, sad, waving, asleep, wilting.
- Reduce motion: no sway, hop or wobble; blink, pose and pet stay; the tear freezes at 0.4.

**Sizes by screen**

| Screen | Size (min) | Pose |
|---|---|---|
| Home | 150 | idle/cheer/droop |
| Lock | 180 (150) | guard/cheer/sleep |
| Break | 230 (170) | droop + tear |
| Recap | 250 (110), minis 48 still | per outcome |
| Celebrate | 260 | cheer |
| Evolve | 280 | cheer |
| Collection hero | 200 (150), tiles 72 still | wave |
| Share sheet | 180 | cheer |
| Settings | 130 | idle |
| Welcome | 350, Bud form | wave |
| Ready | 190, Sprig form | wave |
| Shutdown note | 44, still | idle |
| Promise cheer | 220 | cheer |

---

## 4. Screens

All copy is hard-coded in 19 `*Copy` objects in `core/domain/` (AccountCopy, BreakCopy, WeeklyCardCopy,
CollectionCopy, LockCopy, RecapCopy, HabitsCopy, NightCopy, WeeklyMissedCopy, OnboardingCopy, PromiseListCopy,
WeeklyGoalCopy, WeeklyLockCopy, HomeCopy, PromiseCopy, SettingsCopy, CelebrationCopy, EvolveCopy, ReminderCopy),
plus inline literals listed per screen. The copy is marked **"Final; do not reword"**: lift it 1:1. Not localised.

### 4.1 Onboarding (`feature/onboarding/OnboardingScreen.kt` 402, `OnboardingSteps.kt` 721; copy in `core/domain/OnboardingLayout.kt`)

- Steps 0–7; the progress bar has 7 segments.
- Defaults pre-select Exercise (weekly, 4 days a week) and Read.
- Continue on the habits step persists the draft. `finish()` saves goals and settings, starts the lock, schedules everything, logs `onboarding_completed`, then opens home.

| Step | Screen | Content |
|---|---|---|
| 0 | Welcome | Dawn sky; "KEPT"; "Habits first. Phone after."; "Your apps stay locked until today's habits are done."; Bud WAVE up to 350 (min 120); "Pick my habits" (60 tall). |
| 1 | Account | "Sign in with Google", "It's optional…", two fact rows. Signed in: "Signed in as {email}" + Continue. Otherwise the Google button ("Signing in…") + quiet Skip, with errors. **iOS: add Sign in with Apple.** |
| 2 | Habits | "What habits will you keep?" / "Pick two or three…". A PromiseCard per preset or custom habit; a CadenceChip opens a PromisePage overlay; dashed "Add your own"; footer Continue + count line. |
| 3 | Lock window | "When does the lock run?" WindowBar over 6am–midnight with a live sentence. Steppers "Lock apps from" / "Give up at" (30 minute steps, ≥120 apart). |
| 4 | Shutdown | "Pick a shutdown time"; SprigNote (44pt Sprig). Sliders "Shutdown at" (8pm–2am) and "Phone back at" (5–10am), each with a big time label. Continue turns night lock on; Skip leaves it off. |
| 5 | Exceptions | ExceptionsBody, onboarding mode. **iOS: FamilyActivityPicker.** |
| 6 | Permissions | PermissionsBody. **iOS: Screen Time + Notifications (+ Camera when a photo habit is picked).** |
| 7 | Ready, "How Sprig works" | Dawn sky; title at top 96, 170 wide; Sprig WAVE 190 on the right. Three RuleLines: Growth on greenTint, Padlock on purpleTint, ShieldDuo on `#E3EEFB`, plus a Clock line if a weekly goal was chosen. "Start today" ("Starting…"). |

### 4.2 Home (`feature/home/*`; copy in `core/domain/HomeLayout.kt`)

**Automatic navigation:** an unseen unlock opens `reveal`; otherwise a pending recap is claimed and opens `recap`.

**Layout**
- The sky follows the progress ramp. "done/total" counts habits plus must-do weekly sessions.
- Crest = max(156, textBottom + 12). Sky height = inset + crest + 52.
- Header: StreakPill (32 tall, white@28%, Flame 14, "{n} day streak"), headline 38/38, line 15/20.
- Sprig 150 at the top-right, 14 in. Its top = crest − 100 − 34·(done/total), animated.
- The page lifts 24 into the hill and scrolls, with 20 sides:
  1. Banners.
  2. "Today" + "{done} of {total}".
  3. Rows: roomy for 1–3 habits, compact from 4.
  4. Weekly section.
  5. "Last 7 days" + "Best streak {n}" + the week row.
  6. Shield button.

**Copy and states**
- Headline: "Add a habit." / "One … Ten to go." / "Promise kept." / "Too late to count."
- Line, by priority: no habits / weekly missed / all done ("Apps are open. See you tomorrow.") / past due / on break /
  default "Apps unlock when you finish, or at {give-up}."
- Banners: LockOff → Permissions; FirstLanding ("That's it, you're all set." + "Got it"); TooLate.
- Week row: 30pt circles.
  - DONE: gold.
  - SHIELDED: shieldTint with a 2pt blue ring.
  - TODAY: dashed purple, dash 4 / gap 3.
  - UNPROTECTED: dashed faint.
  - MISSED: `#E6E2EE`.
- Shield button: "Shield ready" or "Shield used this week". It toggles the ink ShieldCard (radius 18, max width 290); tapping the scrim closes it.

**Weekly card** (`HomeWeekly.kt`; copy in `core/domain/WeeklyGoalCard.kt`)
- Header "This week · Sun to Sat". White card, radius 20, 2pt rowLine border.
- Title 17/800. Segment bar of 10pt segments.
- Su–Sa strip of 28pt circles: DONE gold check / SKIPPED grey dash / TODAY dashed / COMING_UP ring / NOT_COUNTED dot.
- Status line: ON_TRACK / TODAY_COUNTS / DONE_TODAY / LOCK_ENDED.
- Today's row.

**Actions**
- Tick → `HabitActions.complete`.
- Photo tick → camera → `files/proof/proof_{ms}.jpg` → complete with the photo.
- Long-press → undo.
- Weekly log / undo.
- "Got it" → firstLandingSeen.

### 4.3 Lock screen (`feature/lock/LockScreen.kt` 371, `LockWeekly.kt` 225, `LockViewModel.kt` 386; copy in `core/domain/LockLayout.kt`, `WeeklyLock.kt`)

**Android only as a screen.** Modes: LOCKED, OPEN, DISMISS. Faces: NIGHT, HABITS, WEEKLY.

| Face | Content |
|---|---|
| Locked (habits) | "{App} can wait." / "Finish your promised habits to unlock."; GUARD; dark tickable rows; Phone + "Break the lock". |
| Open | Gold sky, cream ground; "{App} is open." / "Promise kept. Enjoy it."; "Open {App}". |
| Night | "It's shutdown time." / "Apps open at {time}."; SLEEP. |
| Weekly | "Weekly goal" chip; two-clause headline (36); Su–Sa strip of 34pt circles + legend; gold "Mark today's {activity} done". |

- Sky: lockRamp. Ground `#1B1842`. Sprig 180. Crest = max(232, textBottom + 12).
- **iOS:** the shield shows title and subtitle from LockCopy/NightCopy/WeeklyLockCopy. The ticking, break and moment surfaces become an in-app **"Locked" sheet**.

### 4.4 Break the lock (`feature/lock/BreakLockScreen.kt` 391; copy in `core/domain/BreakLayout.kt`)

**Layout**
- Overcast sky, crest 312 (216 on short screens).
- "Break the lock?" 38/38 in a 190-wide column at (24, 60).
- Sprig 230 DROOP with a tear, overhanging the right edge by 6.
- Bubble "Don't let me wilt.": corners 18/18/4/18, shadow 8, 17pt.
- "What it costs": three CostRows (Wilt, StreakFlame, Ticket), each a 40pt tile.
- "You can unlock in" + clock "0:59" (84pt, or 60 on screens under 760 tall).

**Buttons**
- Primary: "Never mind, go back".
- Quiet red: "Unlock anyway ({s}s)", disabled in `#6E6A88`, then "Unlock for {N} min".

**Copy variants**
- "Sprig drops a level…", or "Sprig wilts until tomorrow." at level 1.
- "Your {n} day streak stays." (only when streak > 0).
- "{left} of 3 breaks left this week."
- Over cap: a dangerTint callout, "This is your fourth break this week, the last resort." + "Today is written off…".

**Behaviour**
- The countdown runs 60s on a monotonic clock and survives the app being killed.
- Analytics: started / cancelled / broken (with `seconds_waited`).

### 4.5 Recap (`feature/recap/RecapScreen.kt` 506; copy in `core/domain/RecapLayout.kt`)

| Outcome | Sky | Headline | Pose |
|---|---|---|---|
| KEPT | gold | Promise kept. | CHEER |
| SHIELD | tide | Shield saved it. | IDLE |
| LOCK_OFF | `#DCD6EA` | The lock was off. | IDLE |
| SLIPPED | overcast | The promise slipped. | DROOP |
| TOO_LATE | `#E9C3B0` | Too late to count. | DROOP |
| WRITTEN_OFF | overcast | Day written off. | DROOP |
| no record | overcast | Nothing recorded. | |

**Layout**
- Crest 352. Sprig 250, top 150 when kept or 172 otherwise.
- Headline 52 (kept) or 40. Line 18 SemiBold, from `RecapCopy.outcomeLine`.
- Stats: "{done} of {total} habits done" | "{n} lock(s) broken", at 28pt.
- Progress card (purplePale, radius 24):
  - "{Next} in {n} days" + "Day {d} of {target}".
  - Mini Sprig 48, bar, next form as a 22% silhouette.
  - Bar: 16 tall track `#DCD6FA`, purple fill, 3pt dots, 26pt knob with a 4pt purple ring.
  - Final form: "Sprig is {Form}, the final form."
- Footer: "Share this look" (kept) or "See my Sprigs", then "Done".
- The animation plays on kept days only (section 2).

### 4.6 Moments (`feature/celebration/*`, `core/ui/Moments.kt`; copy in `core/domain/Moments.kt`)

**Promise kept**
- Gold full screen. Sprig CHEER 260 with pop and a white ring, plus 18 petals.
- "Promise kept." (52), "Day {streak+1} of your streak. Apps are open.", "Tap to carry on".
- A tap anywhere dismisses. A double buzz plays at the start.
- Due when `MomentRules.dueInKept` holds.

**Sprig evolves** (`reveal/{id}`)
- Night sky. "{n} days kept", "Sprig is now {Form}" (44, `#FFF4E4`).
- Sprig CHEER 280 with a gold ring and glow, plus petals.
- "New outfit: {x}. Next up is {next}, at day {d}."
- Buttons: outlined "Share" and gold "Carry on". Marks the unlock seen.

### 4.7 Collection (`feature/gallery/GalleryScreen.kt` 373; copy in `core/domain/CollectionLayout.kt`)

**Hero**
- Tide sky, crest 252. Form name 44.
- "Day {n} of your streak". Pill "{Next} in {n} days" or "Final form". Sprig WAVE 200.

**Grid:** 3 columns of 7 forms ("{k} of 7 reached"). Each tile has radius 22 and a 72pt still Sprig.

| Tile | Look | Note | Tap |
|---|---|---|---|
| CURRENT | purpleTint, purple ring | "You are here" | share sheet |
| REACHED | white | "Reached" | share sheet |
| LOCKED | dashed `#CFC8E6`, silhouette at 16% | "Day {n}" | — |

**Share sheet:** Sprig CHEER 180, name 34, "Reached at a {n}-day streak", the tagline, then "Share this form".

### 4.8 Settings and its sub-pages (`feature/settings/*`; copy in `core/domain/SettingsLayout.kt`)

**Settings tab:** lilac sky, crest 142, "Settings" 40/800, Sprig IDLE 130. Groups:
1. **Your promise:** Your promises / Lock apps from / Give-up time.
2. **Lock:** Exceptions ("{n} apps") / Unlock length after a break (15/30/60 chips) / Permissions ("All set" or "{n} off").
3. **Night lockdown:** a switch; when on, "Starts at" (slider dialog + Custom…) and "Ends at" (validation "Pick an end time 1 to 12 hours after the start.").
4. **Reminders and privacy:** Reminders ("Three nudges a day"); "Send anonymous usage data" ("No name, no email, never which apps you use.").
5. **Account:** "Sign in with Google" when signed out, or the account row + "Sign out" (with a confirm) when signed in. **iOS: add Apple, and Delete account.**
6. History ("Best streak {n}").
7. Privacy line.

**Dialogs:** time picker (12h, Set / Cancel), break length, night start, sign-out confirm, and **LockChangeConfirm**
("Apps are locked right now" / red "Change it anyway").

**Sub-pages**
- **Your promises** (`PromisesScreen.kt`): "Your promises" / "Tap one to change it, even how often."; cards with cadence chip; "Add a habit"; limit text.
- **PromisePage** (`PromiseScreen.kt` 412):
  - Header "Your promise" + Cancel.
  - Sentence at 40/50: "I will [activity] for [30] [minutes], [4 days a week]." Each blank is purple with a 3pt underline and a chevron.
  - Tapping a blank opens an OptionsList card under the sentence (radius 22, 2pt `#B9B0F7`):
    - presets + "Something else…";
    - amounts;
    - units: minutes / pages / times / glasses;
    - Every day / 6…1 days a week.
  - Footer: "Done", plus "Remove habit" / "Delete goal", or "Keep at least one habit every day."
  - On save, the cheer Sprig rises and the page closes at 1500ms.
- **History** (`HistoryScreen.kt`):
  - Up to 14 rows, each with a 14pt dot by outcome (lock-off is a dashed ring), the date, "{d} of {t}", a label (Kept / Shield used / Missed / Too late / Lock was off / Written off) and a weekly-missed line.
  - A row tap opens its recap. Empty: "Your first recap lands after tonight."
- **Exceptions** (`ExceptionsScreen.kt`): "What stays open?"; "Always open" chips; "Your exceptions" with search and app rows with switches. **iOS: replace with FamilyActivityPicker + `Label(token)` rows; keep the title and copy.**
- **Permissions** (`PermissionsScreen.kt`): "Let KEPT do its job"; cards with a tag pill (On / Required / For photo habits / Recommended) and a green check or a "Grant" pill. **iOS cards: Screen Time (Required), Notifications (Recommended), Camera (For photo habits).**

### 4.9 Share card (`core/ui/sprig/ShareCard.kt`)

**Image:** 1080×1350.
- Cream background.
- White card inset 72, radius 56, 3px line.
- Dawn panel (120, 120)–(w−120, 880), radius 40.
- Sprig 640px, its bottom on the panel's bottom edge.
- Headline 76px Display, centred at y 1010.
- Subline 40px muted at y 1080.
- Footer "KEPT · Keep Every Promise Today", 30px, tracking 0.08, at y 1210.

**Share text:** "{headline} · {subline}". **iOS:** `ImageRenderer` + ShareLink.
