# The lock on a real iPhone: what to check

Apple's Screen Time API does nothing in the Simulator, so none of the lock has run anywhere yet.
The rules behind it are tested on the Mac (`cd ios/Packages/KeptLock && swift test`); the part
that talks to Screen Time only builds. This is the walk that finds out whether it works: the M5
list in `IOS-PLAN.md`, step by step, with what you should see.

It needs the screens too (Home, Settings, the Locked screen, the break flow), so run it on a
build where the app shell is connected to the lock: see "What the app has to call" at the end.

Allow about an hour, plus one overnight check. Steps 3, 8 and 9 each wait a few minutes for a
schedule to come round.

## Before you start

1. Put a Debug build on the iPhone: plug it in, unlock it, and run `ios/scripts/run-device.sh`
   (or build and run scheme **KEPT** from Xcode). `APPLE_TEAM_ID` must be in `.env`. All four
   targets must sign: the app and `Monitor`, `ShieldConfig`, `ShieldAction`.
2. In onboarding, add one habit ("Read"), and at "Let KEPT do its job" allow **Screen Time**
   and **Notifications**.
   - You should see Apple's sheet, "KEPT Would Like to Access Screen Time", then Face ID or your passcode.
   - Afterwards iPhone Settings → Screen Time → Apps With Screen Time Access (near the bottom) lists KEPT, switched on.
3. Have two or three other apps to try: Safari, Photos, one you will make an exception (Maps).
4. To read what the lock is doing, connect the phone, open **Console.app** on the Mac, pick the
   iPhone, turn on Action → Include Info Messages, and search `subsystem:com.zenai.kept.ios category:lock`.
   Each refresh writes one line, for example
   `refresh: lock=daily access=granted schedules=2 changed=0 gap=false`, and each wake-up of the
   monitor writes `monitor: kept.daily started`. If a step fails, these lines say where.

**Setting the lock window for a test.** Waiting for 7:00 am is no way to test. Either change the
lock start and give-up time in KEPT's Settings, or run from Xcode with the launch arguments
`-lockFrom N -due N` (minutes of the day: 14:05 is `845`). Set the start **at least three
minutes ahead**, so Screen Time has the schedule well before it is due. Any window works,
however short.

## 1. The lock starts on schedule with the app closed

| Do | You should see |
|---|---|
| Leave "Read" unticked. Set the lock start 4 minutes from now and the give-up time an hour later. | Safari still opens. |
| Swipe KEPT away in the app switcher (force-quit). Lock the phone and wait for the start time. | Nothing yet. |
| A few seconds after the start time, unlock and open Safari. | KEPT's shield instead of Safari (step 2). In Console: `monitor: kept.daily started`, then `refresh: lock=daily`. |
| Wait for the give-up time with KEPT still closed, then open Safari. | Safari opens: the shield is gone. `monitor: kept.daily ended`, `refresh: lock=none`. |

If the shield comes more than a minute late, note how late. Apple delivers these wake-ups when
it chooses; a few seconds is normal.

## 2. The shield

With the lock holding, open Safari.

| Look at | You should see |
|---|---|
| Background | The lock screen's night purple, the whole screen. |
| Picture | Sprig on guard behind the hill, in a round patch of sky, in the form your streak has earned (Bloom on a new install, until the app has drawn its own). |
| Title | "Safari can wait." |
| Line under it | "Finish your promised habits to unlock." |
| Buttons | "Open KEPT" (light, filled) and "Not now". |
| Tap **Not now** | Safari closes to the Home Screen. |
| Open Safari again, tap **Open KEPT** | The shield stays. A notification drops in: "Tap to open KEPT" / "Tick off today's habits to unlock your apps." |
| Tap the notification | KEPT opens on its Locked screen. |

Things to tell me if they differ: the picture's size (too small, too large, cut off), a background
that is not a flat purple, a title that says "This app can wait." for an app that has a name.

## 3. What stays open

| Do | You should see |
|---|---|
| In KEPT: Settings → What stays open → Choose apps. | Apple's own picker, with your apps under categories. |
| Tick **Maps** and one website category or site if offered, then Done. | Back on the page: one row for each, with its icon and name and "Stays open". The count beside "Your exceptions" matches. |
| With the lock holding, open Maps. | Maps opens. |
| Open Safari. | The shield. |
| Open **Phone**. | Phone opens: it can never be locked. |
| Open iPhone **Settings**. | Opens. |
| Open **KEPT**. | Opens. (If KEPT itself is shielded, stop here and tell me: everything else depends on it.) |
| Open **Messages**. | The shield, unless you picked Messages. Nothing is open by default on iPhone except Phone and Settings (decision 2 in `DECISIONS-IOS.md`). |
| In the picker, untick Maps, Done, then open Maps. | The shield, at once. |
| In the picker, tick **Safari**, Done. Open Safari and load any page. | Safari opens, but the page is covered by the shield, named for the site ("example.com can wait."). Sites lock like apps; a site opens only if it is picked too. Tell me if that is not what you want from an excepted browser. |
| In the picker, tick a **whole category** (Games, say), Done. | Every app in it is listed as a row, and each of them opens during the lock. |

A whole category with very many apps is worth one try: Apple caps some token lists at 50, and
whether this one is capped is not documented. If the lock stops working after picking a large
category, that is the cap; tell me the number of rows.

## 4. "Done" lifts the shield at once

| Do | You should see |
|---|---|
| With the lock holding, open KEPT and tick "Read". | The "Promise kept" moment, as on Android. |
| Go straight to Safari. | Safari opens, no shield, within a second. |
| Back in KEPT, undo the tick (long-press), then open Safari. | The shield again. |

Repeat once from the notification, if the reminder actions are connected: "Mark done" on a
reminder, without opening KEPT, should lift the shield too.

## 5. The lock survives a force-quit and a restart

| Do | You should see |
|---|---|
| With the lock holding, force-quit KEPT. Open Safari. | The shield. |
| Restart the iPhone. Unlock it. Open Safari. | The shield, with the right words. |
| Still without opening KEPT, wait for the give-up time and open Safari. | Safari opens. |
| Restart the iPhone **before** a lock start, leave it locked past the start, then unlock and open Safari. | The shield. If Safari opens instead, open KEPT once: the shield should then come up, and I need to know the wake-up was missed. |

## 6. Break, unlock for N minutes, re-lock

| Do | You should see |
|---|---|
| With the lock holding, KEPT → Locked screen → Break the lock. Wait out the countdown and unlock. Break length 15 minutes (Settings). | The break screen as on Android. Sprig wilts, a level is lost. |
| Open Safari. | Opens. Console: `refresh: lock=none`, and `schedules=` one higher than before (the break's own schedule). |
| Force-quit KEPT and wait the 15 minutes. | — |
| Just after the break ends, open Safari. | The shield is back, with KEPT closed. `monitor: kept.breakEnd ended`. |
| Look at the shield's picture. | Sprig drawn wilted (pale): the app drew it again when Sprig wilted. |

Try one 30 minute break too if you have the patience: its schedule is built differently (it
starts 15 minutes in).

## 7. Night lockdown

| Do | You should see |
|---|---|
| Tick "Read" so the daily lock is not holding. Settings → Night lockdown on, "Shutdown at" a few minutes from now (or the nearest step the sliders allow; otherwise do this check at the real time once). | Safari opens until then. |
| Force-quit KEPT. After the shutdown time, open Safari. | The shield: "It's shutdown time." / "Apps open at 7:00 am." (your morning time), Sprig asleep. |
| Open KEPT. | The Locked screen's night face. |
| Break the lock from there. | Apps open for the break, then lock again. |
| Next morning, after the "Phone back at" time and inside the daily window, with today's habit unticked: open Safari. | The shield has changed to the habits face: "Safari can wait." |

## 8. A weekly goal's must-do day

Only if you have a weekly goal whose today is a must-do day (set one at 7 days a week the day
before).

| Do | You should see |
|---|---|
| Tick every daily habit, leave the weekly session unlogged, open Safari inside the window. | The shield with the week's headline, for example "4 days left, 4 to go." / "No exercise yet this week. Do today's session to unlock." |
| Log the session in KEPT, open Safari. | Opens. |

## 9. Midnight with the app closed

| Do | You should see |
|---|---|
| Use KEPT normally one evening, force-quit it, leave the phone overnight. | — |
| In the morning, before opening KEPT, look at Notification Centre. | The recap notification, if the notifications package is connected. |
| Open KEPT. | The recap for yesterday, once; today's habits unticked; the streak as it should be. In Console (if it was attached overnight): `monitor: kept.rollover started` just after 00:00. |

## 10. Cheating attempts are noted

| Do | You should see |
|---|---|
| With the lock holding (a habit unticked, inside the window), go to iPhone Settings → Screen Time → Apps With Screen Time Access and switch KEPT off. | Safari opens: the lock is gone. That is the cheat. |
| Open KEPT. | Home's "Lock is off" card. Console: `refresh: lock=daily access=off ... gap=true`, once. |
| Stay in KEPT, go to the permissions page, allow Screen Time again. | The card goes. Safari is shielded again without restarting anything. |
| Tick the habit. Next day, read the recap. | Yesterday is hollow: "The lock was off. Streak held at N". It did not count and did not break the streak. |
| The same, but with only night lockdown holding (after the give-up time). | No "gap=true", and the day is not marked. |
| Break the lock four times in a week. | The fourth is over the cap and the day is written off, as on Android. |

Two cheats the iPhone cannot note, so you know: setting the iPhone's clock forward ends the lock
(Android is the same), and deleting KEPT removes its shields.

## If something fails

Send me the step, what you saw, a screenshot of the shield if it is about the shield, and the
Console lines from a minute before to a minute after. The most useful lines are the `monitor:`
ones (was the extension woken at all?) and any that say `was not registered` or `could not`.

Two failures have a known first suspect:

- **The lock never starts with the app closed, and there is no `monitor:` line.** Screen Time
  did not wake the extension. Check the monitor target signed with the Family Controls
  entitlement, then look in Console for the `Monitor` process being stopped for memory
  (it has about 6 MB).
- **`kept.daily was not registered`.** Screen Time refused a schedule; the line ends with why.

## What the app has to call

The lock does nothing until the app shell uses it. On the build you test, check that:

- `Dependencies.lockControl` is `LockEnforcer.screenTime(graph:)` (one per process, kept), and
  `refresh()` runs at launch, each time the app comes to the front (after the rollover), and on
  every lock-state change (`Dependencies.stateChanged()`).
- `PermissionsSource` answers `.screenTime` with `ScreenTimeAuthorization.granted()` and
  `.request()`, and refreshes the lock when a request returns true.
- `ExceptionsUI` is built from `ExceptionsPicker` and `ExceptionsRows`.
- `ShieldIconWriter.update(sprig:)` runs at launch and when Sprig's state changes.
- A tap on a notification whose `userInfo["route"]` is `kept://locked` opens the Locked screen.
- `ShieldSurface.shared?.takeLockShown()` is flushed to analytics (`lock_shown`).
