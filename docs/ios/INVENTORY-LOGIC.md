# KEPT Android → iOS: logic and platform inventory

Compiled 2026-11-30 from the Android code on `main` (79bc543). Paths are relative to
`app/src/main/java/com/example/kept/` unless absolute. Tests live in
`app/src/test/java/com/example/kept/`. The repo has **1,281** `@Test`s in total.
The code is the truth; where a spec disagrees, follow the code.

---

## 1. Domain rules (`core/domain`, pure Kotlin, all portable)

### Models (`core/domain/Models.kt`)
- `ProofType { MANUAL, PHOTO }` (TIMER was removed in migration 1→2).
- `SprigPose { IDLE, CHEER, GUARD, DROOP, WAVE, SLEEP }`.
- `SprigForm` (id, threshold in days, tagline):

| Form | id | Threshold | Tagline |
|---|---|---|---|
| SPRIG | 1 | 0 | "Every promise starts small." |
| BUD | 2 | 3 | "Three days. Something is growing." |
| BLOOM | 3 | 7 | "A whole week kept." |
| THICKET | 4 | 14 | "Two weeks. Roots are deep now." |
| GROVE | 5 | 30 | "A month of promises kept." |
| ANCIENT | 6 | 60 | "Sixty days. Older than most habits." |
| CELESTIAL | 7 | 100 | "One hundred days. Beyond ordinary." |

  - `forStreak` = highest threshold ≤ streak. `next` = the next threshold up. `fromId` falls back to SPRIG.
- `SprigState` defaults: level 1, streakDays 0, bestStreak 0, shieldAvailable true, shieldWeekKey "",
  lastRolloverDate null, wilted false, levelGrantedDate null. The form is derived from the streak, never stored.

### `core/domain/Rules.kt`
- **HabitLimits**: MIN 1, MAX 10. `canAdd` = count < 10, `canRemove` = count > 1.
  Copy: "That's the limit: 10 habits. Remove one to add another."
- **LevelRules**: the level never goes below 1; `down` = max(1, l−1).
  - `grantForDay` adds +1 once per day (stores `levelGrantedDate = today`).
  - `revokeForDay` takes it back only if `levelGrantedDate == today`.
- **BreakCap**: 3 breaks per rolling 7 days (not calendar weeks).
  - `usedInWindow` counts breaks in [now−7d, now].
  - `nextBreakIsOverCap` = used ≥ 3, so **the 4th break writes the day off**.
- **StreakRules**:
  - `weekKey` = "{ISO week-year}-W{ISO week}". The shield refills when the ISO week (Monday start) changes.
    Weekly goals use Sunday–Saturday instead. **Keep this mismatch.**
  - `DayOutcome.counts` = allDone && !unprotected && !writtenOff.
  - `hollow` = unprotected && !writtenOff.
  - `apply`, in order:
    1. counts → streak+1.
    2. hollow → nothing changes.
    3. shield available && streak > 0 && !writtenOff → consume the shield, hold the streak.
    4. else → streak 0, `reset = streak > 0`.
  - A written-off day is never shielded (#143). No shield is spent at streak 0.
- **GiveUpTime**:
  - `wraps` = lockFrom > due. When it wraps, `dateOf` = date+1.
  - `instantFor` gives the exact deadline; only ticks strictly before it count.
  - `isPastDue(minute)` = !wraps && minute ≥ due.
- **LockWindowStart.instantFor**: the start of the current or most recent window (yesterday's start if now is before today's).
- **LockPolicy** snapshot fields: lockFromMinute, dueMinute, habitsIncomplete, breakActiveUntil, hardAllowlist,
  userExceptions, launchable, onboardingDone, nightEnabled, nightFrom/UntilMinute, weeklyMustDoIncomplete.
  - `inWindow`: start inclusive, end exclusive, wraps when from > until.
  - Daily lock active = onboardingDone && !onBreak && (habitsIncomplete || weeklyMustDoIncomplete) && in window.
  - Night lock active = onboardingDone && !onBreak && nightEnabled && in night window. A break pauses both.
  - `lockReason`: NIGHT wins over DAILY.
- `Int.minuteOfDayLabel()` formats as "7:00 am".

### Rollover (`core/domain/RolloverEngine.kt`)
- `DayInput.allDone` = habitsTotal > 0 && habitsDoneBeforeDue ≥ habitsTotal && weeklyDoneBeforeDue ≥ weeklyDue.
  A day with no habits never counts.
- `rollover`, in order:
  1. Refill the shield.
  2. Apply StreakRules.
  3. Unlock forms whose threshold == new streak (threshold > 0), on counted days only.
  4. `bestStreak` = max(best, old, new).
  5. Heal the wilt only on a counted day.
  6. `broken` = breaksUsed > 0.
- `recapDayFor`: the first output that used the shield or reset the streak, else the last.
- `pendingDates`: lastRollover+1 (or firstUseDate) up to yesterday, capped at 400 iterations.

### Night lockdown (`core/domain/NightLock.kt`)
- Default 23:00–07:00. The night must be 60–720 minutes long.
- `NightEdit.switch/start/end` returns a confirm (`NIGHT_OFF_WHILE_LOCKED`, `NIGHT_START_`/`NIGHT_END_WHILE_LOCKED`)
  when the new window doesn't cover the old one. Returns null when nothing changed or the input is invalid.
- `NightSliders` use 15-minute steps:
  - FROM: 20:00 + 24 steps (to 02:00).
  - UNTIL: 05:00 + 20 steps (to 10:00).
  - `pickFrom`/`pickUntil` move the other end so the night stays ≤ 12h.

### Weekly goals (`WeeklyGoalRules.kt`, `WeeklyDay.kt`, `WeeklyLock.kt`)
- MIN_DAYS 1, MAX_DAYS 7, DEFAULT_DAYS 3, MAX_GOALS 3. Goals don't count toward the 10 habits.
- Weeks run Sunday–Saturday. `remaining(date)` is 7 on Sunday down to 1 on Saturday.
- `targetFor`:
  - before the goal starts → 0;
  - start week → min(daysPerWeek, remaining(effectiveFrom) − 1);
  - later weeks → daysPerWeek.
- `cannotSkip` = needed > 0 && needed ≥ remaining.
- `week()`:
  - `todayCounts` = today ≠ effectiveFrom && cannotSkip (with `needed` computed before today's session).
  - `isMustDay` = !doneToday && todayCounts.
  - `canStillHitTarget` = needed ≤ remaining − (doneToday ? 1 : 0).
  - Day states: DONE, SKIPPED, TODAY, COMING_UP, NOT_COUNTED.
- `WeeklyDay.outcome`: a goal is due when date > effectiveFrom && todayCounts. Its session counts only if
  completedAt < due.
- `LockScreenKind.of`: NIGHT > WEEKLY (only must-do left) > HABITS.
- `WeeklyHold.left`, `allInTime`, `missed`, `HomeDay.of`.
- `MustDoNotice.decide`: post once per goal per day while the window is open; clear notices that no longer lock.
- `LockNotice.of`: the copy ladder for the ongoing notification.
- `WeeklyGoalLockEdit.confirm`: only while the goal holds the lock. Delete → DELETE_WHILE_LOCKED;
  lowering → LOWER_WHILE_LOCKED.

### Promises (habit ⇄ weekly goal)
- `PromiseList.ordered`: sortOrder, then daily before weekly, then id.
- `PromiseSwitch`: goalStart = min(habitStart, today). Done days this week carry over as sessions.
  `opensLock` = !doneToday && !after.isMustDay.
- `Promise.kt`:
  - PRESETS: Exercise 30 min, Read 10 pages, Practice 20 min, Study 45 min, Tidy room (photo).
  - AMOUNTS: min [5,10,15,20,30,45,60,90]; pages [5,10,20,30,50]; times/glasses 1..10.
  - `PromiseLimits`: the last daily habit can't become weekly.
- `HabitsLayout.kt`:
  - HabitDraft units: min, pages, times, glasses, photo (legacy "check-in").
  - MAX_TITLE 28, MAX_TARGET 999.
  - UNIT_START: min 20, pages 10, times 1, glasses 8.
  - `HabitIconRules.forName` uses keyword prefixes; the fallback icon is "write".

### Gaps, reminders, moments, other rules
- **GapRules**: STALE_AFTER 120 s, WAKE_TAIL 60 s.
  - Verdicts, in order: LOCK_NOT_DUE → PERMISSION_MISSING → NO_HEARTBEAT_YET → SERVICE_ALIVE →
    NIGHT_ONLY_NOT_A_GAP → GAP_LOCKED_APP_USED → GAP_SCREEN_ON → WOKE_AT_END_NOT_A_GAP → DOZE_NOT_A_GAP.
  - On iOS only the permission path matters.
- **ReminderLadder**:
  - MORNING at window start.
  - BEFORE_DUE = max(due−2h, start+30m).
  - LAST_CALL = max(due−30m, start+30m).
  - Drop a rung at or after due, and a rung not strictly after the previous one.
  - Related: `ReminderCopy`, `ReminderActions` (max 3 actions; a photo habit forces "Open KEPT"),
    `ReminderPlan.decide`.
- **Moments**: "Promise kept" plays once per day across all surfaces (`celebrationPendingDate`/`ShownDate`).
- `RecapOutcome.of` priority: KEPT > LOCK_OFF > WRITTEN_OFF > SHIELD > TOO_LATE > SLIPPED.
- `BreakCosts.of`; `BREAK_COUNTDOWN_SECONDS` = 60.
- `LockWindowRules` (onboarding only): 30-minute steps, ≥120 minutes apart, start 06:00–21:30, due ≤ 23:30.
  Settings allows any time, including windows that wrap past midnight.
- `SettingsCopy.BREAK_LENGTHS` = [15, 30, 60]. `HISTORY_DAYS` = 14. `HomeLayout.COMPACT_FROM` = 4.

### Pure test suite to port (becomes the iOS `KeptCore` tests)
- **core/domain: 400 tests in 37 files.**
  - Largest: WeeklyLockCopy 31, RolloverEngine 24, Rules 21, WeeklyLockPolicy 21, RecapLayout 21,
    WeeklyGoalRules 20, WeeklyGoalCard 18, GapRules 17, OnboardingLayout 17, MustDoNotice 14,
    CollectionLayout 13, ReminderLadder 13, ReminderPlan 13, NightWindow 11, PromiseRules 11.
- **core/data (Room/Robolectric): 61.** WeeklyGoalRepository 20, RolloverWeeklyStore 11, HabitActionsWeekly 9,
  NightLockRepository 7, LockState 5, TodaySummary 4, HabitActionsCelebration 3, HabitLimit 2.
- Account 22, Analytics 13, notify/MustDoNotifier 11.

---

## 2. Data model

**Room** (`core/data/db/KeptDatabase.kt`): `kept.db`, version 10, schemas in `app/schemas/1..10.json`.
iOS can start from schema 10.

| Table | Fields |
|---|---|
| habits | id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt |
| habit_entries | id, habitId, date (ISO), progressValue, completedAt?, photoPath?; unique(habitId, date) |
| day_records | PK date; habitsDone, habitsTotal, lockedMillis, breaksUsed, unprotected, broken, writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized, weeklyDue, weeklyDone, weeklyMissed (names joined by "\n") |
| allowed_apps | packageName, label, addedAt → **iOS: an encoded FamilyActivitySelection** |
| lock_breaks | id, timestamp, unlockedUntil, date, levelCost, overCap |
| protection_gaps | id, date, startMillis, endMillis, reason |
| gallery | id, formId, unlockedDate, streakAtUnlock, seen |
| weekly_goals | id, title, iconKey, daysPerWeek, isActive, createdAt, effectiveFrom, sortOrder, targetValue?, unit? |
| weekly_goal_entries | id, goalId, date, completedAt; unique(goalId, date) |

- Undo behaves differently by type:
  - Undoing a habit tick keeps the row with a null `completedAt`.
  - Undoing a weekly session deletes the row.
- Habits and goals share one sortOrder sequence.
- Atomic DAO updates: `addLockedTime`, `recordBreak`, `markUnprotected`, `setHabitCounts`.

**DataStore** (`core/data/prefs/KeptPreferences.kt`) → iOS: App Group `UserDefaults`:

| Key | Default |
|---|---|
| onboarding_done | false |
| onboarding_step | 0 |
| lock_from_minute | 420 |
| due_minute | 1260 |
| break_duration_min | 30 |
| first_use_date | — |
| reminders_enabled | true |
| pending_recap_date | — |
| pending_celebration_date | — |
| shown_celebration_date | — |
| analytics_enabled | true |
| first_landing_pending | — |
| night_lock_enabled | false |
| night_from_minute | 1380 |
| night_until_minute | 420 |
| weekly_must_do_notified | string set of "goalId=isoDate", today only |

- Sprig keys: level, streak, best_streak, shield, shield_week, last_rollover, wilted, level_granted_date.
- `claimPendingRecap()` reads and clears in one atomic step.

**Repositories**
- **HabitRepository**:
  - `countsToday` = completedAt < due.
  - TodaySummary (allDone, allDoneOnTime, anyLate).
  - `markDone` is idempotent and returns Completed(allDoneNow, beforeDue, habitCount, minutesBeforeDue).
- **HabitActions**: one `dayLock` mutex around everything (use an actor on iOS).
  - `complete` finishes the day only if habits are done in time **and** every must-do weekly session was logged in time.
  - `undo` / `undoWeekly` clear the pending celebration and revoke the level.
- **WeeklyGoalRepository**: `addGoal` returns null at 3 goals. Validation: title 1–28, days 1–7,
  target 1–999 with a unit, or both null.
- **SprigRepository.onLockBreak**: level −1, wilted = true.
- **LockRepository.breakLock**: until = now + breakDurationMin, levelCost 1, overCap from BreakCap. Records the break and wilts Sprig.
- **RolloverRunner**:
  - Serialised and idempotent; skipped until onboarding is done.
  - Uses the give-up time in effect **at rollover**.
  - writtenOff = any over-cap break; unprotected = any gap.
  - Then it shows the recap notification and stores `pendingRecapDate`.
- **TimeSource**: an injected `Clock`. Keep this injection on iOS so rules are testable.

---

## 3. Background work → iOS

| Android | iOS replacement |
|---|---|
| RolloverWorker at 00:05 daily, also on resume and from the watchdog | Run rollover on every foreground. Also a DeviceActivity daily schedule (e.g. 00:00–00:15) whose `intervalDidStart` runs rollover in the monitor extension against the App Group store and posts the recap notification. Best-effort `BGAppRefreshTask`. |
| WatchdogWorker every 15 min (heartbeat, gap evidence, service restart) | Not needed: the OS enforces shields. Check `AuthorizationCenter.shared.authorizationStatus` on foreground and in monitor callbacks. If authorization is revoked during the window, record a gap ("A lock permission was off"). |
| ServiceRestartWorker, alarm ladder, BootReceiver | Drop. Shields and schedules survive reboot. |
| Reminder alarms (3 rungs) | `UNCalendarNotificationTrigger`. The copy is fixed when the notification is scheduled, so **reschedule on every state change** (tick, undo, settings, day change). Cancel when the day is done or past due. |
| ForegroundWatcherService 1 s tick, lockedMillis accrual | Shields are declarative (section 4). `lockedMillis` isn't shown since Daybreak, so drop it or derive it. |
| MustDoNotifier at lock start | Post from the monitor extension at the lock window's `intervalDidStart`, or pre-schedule on weekly state change. Clear when the session is logged, the goal is lowered or deleted, or the give-up time passes. |

---

## 4. Lock mechanics: what changes on iPhone

**Portable as-is:**
- LockPolicy window logic (daily OR night, the break pause, windows that wrap past midnight).
- BreakCap and the break flow: 60 s countdown, 15/30/60 min unlock, level cost, wilt, write-off.
- Lock-change confirms.
- MustDoNotice and LockNotice decisions.
- GapRules' permission path.

**Apple's Screen Time API differs:**
1. **No per-launch hook.** Shields are declarative.
   - Default-deny = `shield.applicationCategories = .all(except: exceptionTokens)`, plus web domains.
   - Apply shields at window start; lift them on done, on break, or at window end.
   - The app updates `ManagedSettingsStore` immediately when a habit is ticked.
   - Window boundaries come from `DeviceActivityMonitor` schedules:
     - the daily window, which may wrap past midnight;
     - the night window;
     - a one-off schedule for the end of a break. The minimum schedule interval is 15 min, which the 15/30/60 options satisfy.
   - The number of monitored activities is limited, and callbacks can be late.
2. **Apps are opaque tokens.** There are no package names and no installed-app list.
   - Exceptions are chosen in `FamilyActivityPicker` and shown with `Label(token)`.
   - AllowlistResolver, InstalledAppsSource and the static allowlist all disappear. Phone, Settings and emergency calls can't be shielded anyway.
3. **The lock screen is a `ShieldConfiguration` extension:** icon, title, subtitle, up to 2 buttons and a background colour, with no custom view.
   - No habit ticking and no live Sprig on the shield.
   - `ShieldActionDelegate` can only `.close`, `.defer` or `.none`. To get the user into KEPT, post a local notification that deep-links there.
   - The break flow, in-shield ticking, weekly "mark done", the Promise-kept moment and "Open {App}" all move into the KEPT app.
   - The Phone button isn't needed, because Phone is never shielded.
4. Gap evidence, Doze and heartbeat are Android-only. The only real gap on iOS is Screen Time authorization being revoked (or shields failing to apply).
5. `lock_shown`: the shield extension can bump a counter in the App Group, and the app flushes it to PostHog. The count won't map 1:1 to app launches.
6. **No ongoing foreground notification.** Optionally use a Live Activity later.
7. **Reminder actions:** a "Mark done" action can run in the background, write to the shared database and lift shields. Keep excluding photo habits.
8. **The app and its extensions need a shared store:** an App Group container holding SQLite (GRDB) plus shared UserDefaults. The monitor extension has a memory limit of about 6 MB.
9. **Permissions on iOS:** FamilyControls `.individual`, notifications and camera. Usage access, overlay, battery and exact alarms all go away.

---

## 5. Notifications

Android channels: `kept_lock` (low), `kept_recap` (default), `kept_reminder` (high). Notifications deep-link to `home`, `recap` or `settings`.

| Notification | Copy | Trigger | iOS |
|---|---|---|---|
| Ongoing lock status | `LockNotice.of` ladder ("Apps locked until 9:00 pm", "Lock paused", …) | service lifetime | drop (in-app only) |
| Recap | Title priority: "Sprig evolved into {Form}" > "The lock was off. Streak held at {n}" > "Yesterday's promise was kept" > "Shield used. Streak held at {n}" > "Streak reset. Today is a fresh start" > "Yesterday, wrapped up". Body: "{done} of {total} habits · {streak} day streak" | after a rollover | keep |
| Reminder ×3 | MORNING: "{n} thing(s) today" / "Apps lock until they're done. You have until {due}." Later rungs: "{duration} left. {streak}-day streak on the line." Actions: "Mark done" / "Done: {title}" / "Open KEPT" | ladder | keep |
| Protection lost | "The lock stopped" / "{reason}. Today won't count, but your streak is safe." | gap | keep (authorization revoked) |
| Lock off / Restarting | | Android restart ladder | drop |
| Day complete | "All habits done" / "Apps are open. Promise kept." | day finished while no KEPT UI is in front | keep |
| Must-do (10000+goalId) | "No {activity} yet this week" / "{done} of {target} {activity} so far this week"; body "Only {N days} left and you need {n}. Your apps are locked until today's session is done." | once per goal per day at lock start; **not** gated by the Reminders switch | keep |

---

## 6. Analytics (PostHog)

**Gate**
- `capture`/`screen` are dropped when analytics are off. `register` is not gated.
- `setEnabled(true)` opts in, then captures `analytics_opt_in`.
- `setEnabled(false)` captures `analytics_opt_out`, then opts out.
- **Never `identify`.** No app names, habit titles or labels in any property.

**SDK config:** sessionReplay off, surveys on, captureScreenViews off, error autocapture on.
A blank token or host means a no-op.

**Super properties:** app_version, habit_count (live), streak (live), plus iOS `os_version` and `device_model`
in place of android_sdk and manufacturer.

**Events:**

| Event | Properties |
|---|---|
| habit_completed | before_due, minutes_after_lock_start, source app\|notification |
| habit_completion_undone | — |
| day_completed | habit_count, minutes_before_due |
| rollover | kept, protected, streak, form |
| form_evolved | from, to |
| lock_shown | minutes_to_due |
| lock_break_started / lock_break_cancelled | — |
| lock_broken | seconds_waited |
| protection_gap_recorded | reason |
| reminder_fired | kind |
| reminder_action_tapped | kind, action |
| exception_added / exception_removed | — |
| habit_added | proof_type |
| habit_removed | — |
| settings_changed_during_lock | setting |
| permission_granted / permission_denied | permission (iOS: screen_time, notifications, camera) |
| onboarding_step_viewed | step |
| onboarding_completed | habit_count |
| share_card_generated | — |
| analytics_opt_in / analytics_opt_out | — |

Android-only events: service_restart_attempted, lock_off_notification_shown.

**Screens:** Home, Gallery, Settings, Recap, Exceptions, "Your promises", "Add habit", "Edit habit",
"Add weekly goal", "Edit weekly goal", Permissions, History, Reveal. Onboarding sends `$screen` "Onboarding"
with `onboarding_step`.

---

## 7. Account (Supabase)

**Sign in with Google**
1. Nonce: 32 random bytes, hex. Hashed = SHA-256 hex of the raw string.
2. Get a Google ID token, using the hashed nonce.
3. `signInWithIdToken(provider: .google, idToken, nonce: raw)`.

**States:** Restoring / SignedOut / SignedIn(email, displayName from full_name or name).

**Error copy:** "Sign-in cancelled." / "Couldn't sign in. Check your connection and try again." /
"Couldn't sign in. Try again in a moment."

**Sign out:** `signOut()`; if that fails, `clearSession()`; then forget the Google account. It never throws.

**Delete account (#195): branch `origin/issue-195-delete-account`, NOT on main.**
- Calls `rpc("delete_my_account")`.
- On success: `clearSession()`, then "Your account was deleted. Your habits are still here."
- On failure: stays signed in and shows an error.
- Server SQL (`supabase/migrations/20261124000000_profiles.sql` on that branch):
  - a `profiles` table with RLS;
  - a `handle_new_user` trigger;
  - a security-definer `delete_my_account()`.
- The App Store requires account deletion (guideline 5.1.1(v)).

**Privacy invariant:** no habit or check-in data ever goes to the server.

**iOS additions**
- Google: GoogleSignIn-iOS with an **iOS OAuth client ID** and its reversed-client-ID URL scheme.
  `serverClientID` = the web client `879061011325-jn85hk51r5kr20daf7of0aus8lqfcd25.apps.googleusercontent.com`.
  The iOS client ID must also be in Supabase Google "Authorized Client IDs".
- **Sign in with Apple** (AuthenticationServices → `signInWithIdToken(provider: .apple)`). Guideline 4.8 requires it.

**Config:**
- `SUPABASE_URL` (default `https://kyoxnvrgrydqyftpyovp.supabase.co`)
- `SUPABASE_PUBLISHABLE_KEY`
- `GOOGLE_WEB_CLIENT_ID`
- `POSTHOG_PROJECT_TOKEN`, `POSTHOG_HOST`

---

## 8. Dependencies

| Android | iOS |
|---|---|
| Compose, Material3, Navigation | SwiftUI, NavigationStack |
| Room | GRDB in the App Group container |
| DataStore | `UserDefaults(suiteName:)` |
| WorkManager / AlarmManager | DeviceActivityMonitor, UNUserNotificationCenter, BGTaskScheduler |
| Hilt | plain init injection / Environment |
| Coroutines + Mutex | Swift concurrency + actors |
| posthog-android | posthog-ios |
| supabase-kt | supabase-swift (Auth, PostgREST) |
| Credential Manager | GoogleSignIn-iOS + AuthenticationServices |
| UsageStats / overlay / FGS | FamilyControls, ManagedSettings(UI), DeviceActivity |
| FileProvider share | ShareLink / UIActivityViewController |
| JUnit, Robolectric, Roborazzi | Swift Testing / XCTest, swift-snapshot-testing |

**Assets:**
- Fonts: `app/src/main/res/font/bricolage_grotesque_{medium,semibold,bold,extrabold,display_extrabold}.ttf`.
- Licence: `app/src/main/assets/licenses/OFL.txt`.
- Light mode only. Respect reduce-motion.

## 9. Debug tooling to port

- **DebugSeeder:**
  - habits Exercise 30 min and Read 10 pages;
  - 13 past days, with day 5 a shielded miss, so the streak is 12;
  - Bud and Bloom unlocked;
  - today 0 of 2 done.
  Triggered by `seed=true` (on iOS, a launch argument).
- Lock window override via `lock_from`/`due` debug extras.
- Injected Clock.

## Decisions still in force (DECISIONS.md)

- Default-deny lock. The escape hatch (break) always works.
- **Level vs streak:**
  - Level is a same-day reward, given once per day only if done on time.
  - A break costs a level.
  - Streak and evolution are decided only at rollover.
- **Breaks:**
  - A day with a break still counts if the habits are done.
  - Only an over-cap break writes the day off.
  - Written-off days can't be shielded.
- **Give-up time:**
  - The value in effect at rollover is used.
  - Home stays usable after the give-up time; late ticks are recorded but don't count.
- **Lock changes during an active lock are confirmed, not blocked.** Which lock is asked about:

| Change | Asks while |
|---|---|
| Lock window, habit removal, lowering or deleting a must-do goal, switching every day → weekly | daily lock |
| Exceptions | either lock |
| Night changes | night lock |

- **Unprotected days:** hollow (never count, no wilt). Night-only gaps are never recorded.
- The celebration trigger is stored, not signalled. It plays once per day.
