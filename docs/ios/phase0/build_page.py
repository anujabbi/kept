#!/usr/bin/env python3
"""Builds the Phase 0 sign-off page (index.html) from the captures. Usage: build_page.py <out_dir>"""
import html, os, sys
out = sys.argv[1]
SAME, DIFF, DROP, ADD = "same", "differs", "dropped", "added"
TAG = {SAME: "Same on iPhone", DIFF: "Differs on iPhone", DROP: "Android only", ADD: "New on iPhone"}
# (id, title, [media], tag, android note, iphone plan)
# media: "s/name" screenshot, "c/name" clip, "g/name" test golden
SECTIONS = [
 ("onboarding", "Onboarding", "Eight screens, steps 0 to 7. The progress bar counts 7.", [
  ("Welcome", ["s/onb0_welcome"], SAME, "Dawn sky, Bud waving, one button.", "Identical layout, copy and Sprig."),
  ("Account", ["s/onb1_account"], DIFF, "Sign in with Google, or Skip.", "Adds a Sign in with Apple button next to Google (App Store rule 4.8). Everything else is the same, and Skip stays."),
  ("Habits", ["s/onb2_habits", "s/onb2_promise_overlay"], SAME, "Preset cards, cadence chip opens the promise sentence, dashed “Add your own”.", "Identical."),
  ("Lock window", ["s/onb3_window"], SAME, "Window bar from 6 am to midnight, two steppers in 30 minute steps.", "Identical."),
  ("Shutdown", ["s/onb4_shutdown"], SAME, "Two sliders, Sprig note, Continue turns night lockdown on.", "Identical."),
  ("Exceptions", ["s/onb5_exceptions", "s/onb5_exceptions_one_on"], DIFF, "“Always open” chips, then a searchable list of installed apps with switches.", "Same title and copy. The list is replaced by Apple’s app picker (iOS does not let an app read the list of installed apps), and the chosen apps show as rows underneath. The “Always open” chips become one line: “Phone, Messages… and emergency calls are never locked.”"),
  ("Permissions", ["s/onb6_permissions"], DIFF, "Four cards: usage access, display over other apps, notifications, battery exemption.", "Three cards: Screen Time (Required), Notifications (Recommended), Camera (For photo habits). Same card design, tag pills and Grant button."),
  ("How Sprig works", ["s/onb7_ready"], SAME, "Three rules, plus a fourth line when a weekly goal was picked.", "Identical."),
  ("Step slide", ["c/onboarding_slide"], SAME, "Forward slides a third of the width with a spring, Back reverses it.", "Same spring and distance."),
 ]),
 ("home", "Home", "Compact sky with a 150pt Sprig that climbs as habits get ticked.", [
  ("First landing", ["s/home_first_landing"], SAME, "One-time “That’s it, you’re all set.” card after onboarding.", "Identical."),
  ("Nothing done", ["s/home_seeded_0of2", "s/home_thicket_0of2"], SAME, "Night sky, streak pill, week row, shield button.", "Identical."),
  ("Tick: sky ramp and Sprig rise", ["c/home_tick_sky_rise", "s/home_seeded_1of2"], SAME, "Sky colour moves one step over 700 ms, Sprig rises over 800 ms with a small overshoot. Haptic on the tick.", "Same timings and easing. The haptic becomes the iPhone success tap."),
  ("All done", ["s/home_done", "s/home_done_weekly_done"], SAME, "Gold sky, “Promise kept.”, rows show “Done. Hold to undo”.", "Identical."),
  ("Weekly goal card", ["s/home_partial_weekly", "s/home_weekly_added", "s/home_weekly_mustdo"], SAME, "Segment bar, Su to Sa strip, status line, today’s row. Third shot is a must-do day.", "Identical."),
  ("Past the give-up time", ["s/home_past_due_night", "s/home_late_partial", "s/home_late_done"], SAME, "Too-late banner, rows read “Too late”, headline “Too late to count.”", "Identical."),
  ("On a break", ["s/home_on_break", "s/home_written_off"], SAME, "“Lock paused for a break. Apps lock again soon.” Sprig is wilted.", "Identical."),
  ("Wilted, streak reset", ["s/home_wilted_streak_reset", "s/home_after_written_off"], SAME, "Back to the base Sprig at a 0 day streak.", "Identical."),
  ("Shield card", ["s/home_shield_card", "s/home_after_shield"], SAME, "“Shield ready” opens the ink card; the week row marks the saved day in blue.", "Identical."),
  ("Lock is off", ["s/home_lock_off_banner"], DIFF, "Banner when usage access is off, with Fix leading to Permissions.", "Same banner, shown when Screen Time access is off. The copy line names Screen Time instead of usage access."),
  ("Locked banner", [], ADD, "Not on Android: the lock is its own full-screen activity.", "While a lock holds, Home shows a “Locked” banner that opens the in-app Locked screen (see Lock below)."),
  ("No habits", ["g/home_no_habits"], SAME, "“Add a habit.” with the dashed first-habit row. From the test goldens; I could not reach it by hand because the last habit cannot be removed.", "Identical."),
  ("Sprig: hop, follow, pet, sleep, blink", ["c/sprig_interactions"], SAME, "Tap hops, a drag makes the eyes and body follow, a rub pets (blush), 12 s idle puts Sprig to sleep, blinks every 2 to 5.5 s.", "Same motion constants, drawn from the same vector paths."),
 ]),
 ("lock", "Lock", "This is the one place iPhone cannot work the Android way. Please read the right-hand column closely.", [
  ("A locked app is opened", ["c/lock_intercept", "s/lock_habits", "s/lock_habits_2"], DIFF, "KEPT’s own full screen appears over the app: “Chrome can wait.”, guarding Sprig, tickable rows, Phone, Break the lock.", "iOS shows its own shield over the app. We control only its colours, icon, title, subtitle and two buttons: night-purple background, guarding Sprig as the icon, “{App} can wait.” / “Finish your promised habits to unlock.”, buttons “Open KEPT” and “Not now”. Rows cannot be ticked on the shield."),
  ("Getting from the shield into KEPT", [], ADD, "Not needed on Android.", "Apple gives no way to open an app from a shield. “Open KEPT” posts a notification, “Tap to open KEPT”; tapping it opens the in-app Locked screen. That is one extra tap compared with Android."),
  ("In-app Locked screen", ["s/lock_habits_2"], DIFF, "The lock screen itself.", "A screen inside KEPT that looks like the Android lock screen: same sky, Sprig, rows that tick, and “Break the lock”. The Phone button is dropped because Phone is never locked on iPhone."),
  ("Weekly goal lock", ["c/lock_ticks_to_weekly", "s/lock_weekly"], DIFF, "After the daily habits, a must-do weekly session keeps the lock: chip, two-clause headline, week strip, gold “Mark today’s {activity} done”.", "Shield shows the weekly headline as title. The full face lives on the in-app Locked screen, unchanged."),
  ("Last tick: moment, then open", ["c/lock_last_tick_moment_open", "s/lock_open"], DIFF, "The last tick plays “Promise kept.” then the gold open face with “Open Chrome”.", "Same moment, then the open face reads “Apps are open.” with a “Done” button. iOS cannot launch the app you were heading to. Shields lift at once."),
  ("Night lockdown", ["s/lock_night"], DIFF, "“It’s shutdown time.” / “Apps open at 7:00 am.”, sleeping Sprig.", "Shield shows the same two lines. The in-app Locked screen shows this face."),
  ("Lock keeps itself alive", ["s/notifications_shade"], DROP, "A permanent notification (“2 habits and 1 weekly session left today · Apps locked until 9:00 pm”), a watchdog, and “The lock stopped” when Android kills it.", "Not needed: iOS enforces the shield itself. The permanent notification and the restart ladder are dropped. “The lock stopped” is kept only for Screen Time access being switched off."),
 ]),
 ("break", "Break the lock", "Reached from the lock screen on Android, from the in-app Locked screen on iPhone.", [
  ("Intro and countdown", ["c/break_intro", "s/break_counting"], SAME, "Sprig rises from below after 300 ms, the speech bubble pops at 1.2 s, the 60 s clock runs.", "Identical, same timings."),
  ("Sprig fades as the clock runs down", ["s/break_nearly_done", "s/break_ready"], SAME, "Sprig loses colour and the plea fades, second by second. At zero: “You can unlock now” / “Unlock for 15 min”.", "Identical."),
  ("Costs by break number", ["s/break_1", "s/break_2", "s/break_3"], SAME, "“Sprig drops a level and wilts until tomorrow.” and “2 / 1 / 0 of 3 breaks left this week.”", "Identical."),
  ("Fourth break, the last resort", ["s/break_last_resort", "s/break_last_resort_ready"], SAME, "Red callout: “This is your fourth break this week, the last resort.” / “Today is written off…”", "Identical."),
  ("After the break ends", [], DIFF, "The watcher re-locks when the break runs out.", "A one-off Screen Time schedule puts the shields back when the break ends. iOS needs schedules of at least 15 minutes, which fits the 15 / 30 / 60 choices."),
 ]),
 ("recap", "Recap", "Opens on its own the morning after. All six outcomes captured by moving the emulator clock day by day.", [
  ("Kept, with the animation", ["c/recap_kept", "s/recap_kept"], SAME, "Petals fall, the bar grows after 0.9 s, the knob pops at 2 s. “Share this look” / “Done”.", "Identical animation and layout."),
  ("Shield saved it", ["s/recap_shield"], SAME, "Tide sky, “Your weekly shield kept the 14-day streak alive.”", "Identical."),
  ("The lock was off", ["s/recap_lockoff", "c/recap_lockoff"], DIFF, "Lilac sky, “That one is on us.” Shown when the lock service was down during the window.", "Same screen. The only cause on iPhone is Screen Time access being switched off during the window."),
  ("The promise slipped", ["s/recap_slipped"], SAME, "Overcast sky, drooping Sprig with a tear, “Tomorrow is fresh.”", "Identical."),
  ("Too late to count", ["s/recap_too_late"], SAME, "“Everything got ticked after the give-up time. Streak reset.”", "Identical."),
  ("Day written off", ["s/recap_written_off"], SAME, "“A fourth break this week, so today does not count.”", "Identical."),
  ("Final form", ["g/recap_final"], SAME, "“Sprig is Celestial, the final form.” From the test goldens (needs a 100 day streak).", "Identical."),
  ("Share", ["s/recap_share_system_sheet"], DIFF, "Android share sheet with the 1080×1350 card.", "Same card image, shared through the iOS share sheet."),
 ]),
 ("moments", "Moments", "Full-screen celebrations.", [
  ("Promise kept", ["c/home_last_tick_moment", "s/moment_promise_kept"], SAME, "Gold screen, Sprig pops up, a white ring expands, 18 petals fall, double buzz. Tap anywhere to carry on.", "Identical. The buzz becomes two light taps."),
  ("Sprig evolves", ["c/evolve", "s/evolve"], SAME, "Night sky, “14 days kept / Sprig is now Thicket”, gold ring, petals, Share and Carry on.", "Identical."),
  ("Promise saved", ["c/promise_save_cheer"], SAME, "Cheering Sprig rises from the bottom of the promise page, then the page closes at 1.5 s.", "Identical."),
 ]),
 ("collection", "Sprig collection", "The Sprig tab.", [
  ("Collection", ["s/collection", "s/collection_thicket"], SAME, "Hero with the current form and a waving Sprig, then a 3 column grid of the 7 forms.", "Identical."),
  ("Form sheet", ["s/collection_share_sheet"], SAME, "Bottom sheet: cheering Sprig, name, “Reached at a 7-day streak”, tagline, “Share this form”.", "Same sheet as a native iOS sheet with the same contents."),
  ("All seven reached", ["g/collection_day100"], SAME, "From the test goldens.", "Identical."),
 ]),
 ("settings", "Settings", "The Settings tab, its dialogs and its sub-pages.", [
  ("Settings", ["s/settings_top", "s/settings_bottom", "s/settings_night_on"], DIFF, "Groups: Your promise, Lock, Night lockdown, Reminders and privacy, Account, History.", "Same groups and rows. Account adds “Sign in with Apple” and, when signed in, “Delete account” (Apple requires it)."),
  ("Break length", ["s/settings_dialog_break_length"], SAME, "15 / 30 / 60 chips.", "Identical."),
  ("Night start and end", ["s/settings_dialog_night_start", "s/settings_dialog_night_end"], SAME, "Slider dialog with “Custom…”, and a time picker for the end.", "Identical slider dialog."),
  ("Time picker", ["s/settings_dialog_time_picker"], DIFF, "Android’s clock dial in KEPT colours.", "Question for you: build the same clock dial, or use the iPhone wheel picker inside the same card? I recommend the wheel: it is what iPhone users expect and the dial is an Android idiom."),
  ("Changing the lock while locked", ["s/settings_lock_change_confirm"], SAME, "“Apps are locked right now” with a red “Change it anyway”.", "Identical."),
  ("Account", ["s/settings_sign_in_error", "g/settings_account_signed_in", "g/settings_sign_out_confirm"], DIFF, "Sign-in error line (“Sign-in cancelled.”), signed-in row and sign-out confirm (last two from the test goldens; the emulator has no Google account).", "Same rows and copy, plus Apple sign-in and Delete account."),
  ("Your promises", ["s/promises", "s/promises_with_weekly"], SAME, "Cards with cadence chips, “Add a habit”, count line.", "Identical."),
  ("Promise page", ["s/promise_edit", "s/promise_add", "s/weekly_goal_edit", "s/promise_weekly_goal"], SAME, "Fill-in-the-blanks sentence. Edit shows “Remove habit” or “Delete goal”.", "Identical."),
  ("Promise page options", ["s/promise_options_activity", "s/promise_options_amount", "s/promise_options_unit", "s/promise_options_cadence", "s/promise_custom_typing", "s/promise_custom_typed"], SAME, "Each blank opens an options card. “Something else…” types a custom activity.", "Identical."),
  ("History", ["s/history", "s/history_mixed"], SAME, "Last 14 days with an outcome dot and label. A row opens that day’s recap.", "Identical."),
  ("Exceptions", ["s/exceptions"], DIFF, "Searchable installed-app list with switches.", "Apple’s app picker plus rows for what was picked, as in onboarding."),
  ("Permissions", ["s/permissions_all", "s/permissions_missing", "s/settings_permissions_off"], DIFF, "Four Android permissions.", "Three cards: Screen Time, Notifications, Camera."),
 ]),
]
QUESTIONS = [
 ("Lock treatment", "Is shield + notification hop + in-app Locked screen acceptable, knowing rows cannot be ticked on the shield itself?"),
 ("Default exceptions", "On iPhone nothing can be pre-exempted by name. OK to pre-pick nothing and show a hint to add Messages, Maps, Camera, Clock if wanted? (Phone is never locked.)"),
 ("Bundle IDs", "Keep com.zenai.kept.ios, .monitor, .shieldconfig, .shieldaction and the app group group.com.zenai.kept?"),
 ("Time picker", "iPhone wheel picker in the KEPT card (my recommendation), or a port of the Android clock dial?"),
 ("App Store name and rating", "List as “KEPT” with the same age rating as Play?"),
 ("Version", "Start iPhone at 1.0, or match Android’s 2.2?"),
]
def media(m):
    kind, name = m.split("/")
    if kind == "c":
        return f'<figure class="shot clip"><video src="c/{name}.mp4" controls muted playsinline preload="metadata"></video><figcaption>clip</figcaption></figure>'
    cap = "test golden" if kind == "g" else "emulator"
    return f'<figure class="shot"><img src="{kind}/{name}.jpg" alt="{html.escape(name)}" loading="lazy"><figcaption>{cap}</figcaption></figure>'
e = html.escape
p = []
n_items = sum(len(s[3]) for s in SECTIONS); counts = {k: sum(1 for s in SECTIONS for i in s[3] if i[2] == k) for k in TAG}
p.append(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "page_head.html")).read())
p.append(f'''<header class="top"><div class="wrap"><p class="eyebrow">KEPT for iPhone · Phase 0</p><h1>Every Android screen, and what iPhone will do with it</h1>
<p class="lede">Captured on the kept_api35 emulator from main at 79bc543 (v2.2) on 1 December 2026. Left of each row is Android today. Right is the plan for iPhone. Nothing gets built until you sign this off.</p>
<ul class="tally"><li><b>{counts[SAME]}</b> same</li><li class="t-differs"><b>{counts[DIFF]}</b> differ</li><li class="t-added"><b>{counts[ADD]}</b> new on iPhone</li><li class="t-dropped"><b>{counts[DROP]}</b> Android only</li></ul>
<nav>{"".join(f'<a href="#{s[0]}">{e(s[1])}</a>' for s in SECTIONS)}<a href="#questions">Questions</a></nav></div></header><main class="wrap">''')
for sid, title, blurb, items in SECTIONS:
    p.append(f'<section id="{sid}"><h2>{e(title)}</h2><p class="blurb">{e(blurb)}</p>')
    for name, med, tag, android, iphone in items:
        p.append(f'<article class="row {tag}"><div class="android"><h3>{e(name)}</h3><p>{e(android)}</p><div class="shots">{"".join(media(m) for m in med) or "<p class=none>No Android screen.</p>"}</div></div>'
                 f'<div class="iphone"><span class="tag">{TAG[tag]}</span><p>{e(iphone)}</p></div></article>')
    p.append('</section>')
p.append('<section id="questions"><h2>Questions for you</h2><p class="blurb">These need an answer before Milestone 1. Reply in the session with the numbers.</p><ol class="qs">')
p += [f'<li><b>{e(a)}.</b> {e(b)}</li>' for a, b in QUESTIONS]
p.append('''</ol><h2>What I noticed on the way</h2><ul class="notes">
<li>Marking a must-do weekly session done on the lock screen drops straight into the app with no moment; the “Promise kept” moment then plays the next time KEPT opens. I will copy that behaviour as it is unless you say otherwise.</li>
<li>When Settings is scrolled, rows slide under the status bar clock. I will keep content clear of the iPhone status bar rather than copy that.</li>
<li>Not captured live, taken from the test goldens instead: Home with no habits, the signed-in account row, the sign-out confirm, the final-form recap and the full collection.</li>
<li>Not captured: the recap “Nothing recorded” state, and a full 60 second clip of Sprig fading on the break screen (two stills stand in).</li></ul></section></main>''')
open(os.path.join(out, "index.html"), "w").write("\n".join(p))
print(n_items, "rows", counts)
