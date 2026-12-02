// Hand-written scenarios for what the reflective harness cannot reach or should sweep exhaustively.
// Manual.swift mirrors this file line for line.
import com.example.kept.core.domain.*
import java.io.PrintWriter
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class Lcg(var s: Long) {
    fun next(n: Int): Int { s = s * 6364136223846793005L + 1442695040888963407L; return ((s ushr 33) % n).toInt() }
}

lateinit var mout: PrintWriter
fun m(key: String, value: Any?) { mout.println(key + "\t=> " + canon(value)) }

fun manualScenarios(out: PrintWriter) {
    mout = out
    enumsScenario()
    closuresScenario()
    orderedScenario()
    progressScenario()
    weekScenario()
    layoutScenario()
    smallSweeps()
    rolloverChain()
    unicodeScenario()
    zoneScenario()
}

fun enumsScenario() {
    for ((name, c) in enumClasses.toSortedMap()) m("enum $name", c.enumConstants.map { camel((it as Enum<*>).name) })
}

fun closuresScenario() {
    val hard = Allowlist.build(listOf("com.spotify.music", " ", ""))
    m("pickable strings", Allowlist.pickable(PKGS, { it }, hard))
    m("pickable pairs", Allowlist.pickable(PKGS.mapIndexed { i, p -> i to p }, { it.second }, hard).map { it.first })
    val rnd = Lcg(42)
    val kinds = GapEvidence.Kind.entries
    val pkgs = listOf(null, "com.zenai.kept", "com.instagram.android", "com.spotify.music", "com.android.settings")
    for (i in 0 until 4000) {
        val n = rnd.next(13)
        val events = (0 until n).map { GapEvidence.Event(kinds[rnd.next(kinds.size)], rnd.next(8) * 1000L, pkgs[rnd.next(pkgs.size)]) }
        m("fold $i", GapEvidence.fold(events, "com.zenai.kept") { it == "com.instagram.android" })
    }
    for (t in listOf(-0.5f, 0f, 0.05f, 0.1f, 0.25f, 0.49f, 0.5f, 0.51f, 0.75f, 0.9f, 1f, 1.2f)) {
        m("knob linear $t", RecapMotion.knobScale(t) { it })
        m("knob square $t", RecapMotion.knobScale(t) { it * it })
    }
}

fun orderedScenario() {
    val rnd = Lcg(99)
    for (i in 0 until 4000) {
        val n = rnd.next(9)
        val items = (0 until n).map { k ->
            val id = 1L + rnd.next(3); val weekly = rnd.next(2) == 0; val order = rnd.next(3)
            PromiseItem(id, if (weekly) 3 else null, "t$k", "write", "a", order)
        }
        m("ordered $i", PromiseList.ordered(items).map { it.title + ":" + it.key + ":" + it.chip })
    }
}

fun progressScenario() {
    for (streak in -2..130) for (grows in listOf(false, true)) {
        val p = RecapProgress.of(streak, grows)
        m("progress $streak $grows", p)
        if (p is RecapProgress.Toward) m("daysLeft $streak $grows", p.daysLeft)
    }
}

fun weekScenario() {
    val sun = LocalDate.of(2026, 11, 22)
    val effs = listOf(-21, -7, -1, 0, 1, 2, 3, 4, 5, 6, 7, 9)
    val todays = listOf(0, 1, 2, 3, 4, 5, 6, 7, 10)
    for (dpw in 1..7) for (eff in effs) for (t in todays) for (mask in 0 until 128) {
        val goal = WeeklyGoalRules.Goal(dpw, sun.plusDays(eff.toLong()))
        val sessions = (0 until 7).filter { mask and (1 shl it) != 0 }.map { sun.plusDays(it.toLong()) }.toSet()
        val today = sun.plusDays(t.toLong())
        val w = WeeklyGoalRules.week(goal, sessions, today)
        val key = "$dpw $eff $t $mask"
        m("week $key", w)
        m("card $key", WeeklyCard.of("Exercise", w, lockEndedToday = mask % 2 == 0, goalTarget = if (mask % 3 == 0) "30 min" else null, daysPerWeek = if (mask % 5 == 0) null else dpw))
        m("lock $key", WeeklyLockScreen.of("Tidy room", w, dpw, if (mask % 3 == 0) null else "1 time"))
        m("notice $key", listOf(MustDoNotice.title("Exercise", w.done, w.target), MustDoNotice.body(w.remaining, w.needed)))
        // The day as the rollover closes it: sessions logged at i seconds, due at 3.5 seconds.
        if (t < 7) {
            val logged = sessions.associateWith { (it.toEpochDay() - sun.toEpochDay()) * 1000L }
            val goals = listOf(WeeklyDay.Goal("Exercise", dpw, goal.effectiveFrom, logged), WeeklyDay.Goal("Read", 7, sun.minusDays(30), logged))
            m("outcome $key", WeeklyDay.outcome(goals, today, 3500L))
        }
    }
    // Switching a habit to weekly: done days across last week and this one.
    for (days in 1..7) for (start in listOf(-40, -3, 0, 2, 4, 9)) for (t in 0..6) for (mask in 0 until 1024 step 7) {
        val done = (0 until 10).filter { mask and (1 shl it) != 0 }.map { sun.plusDays(it.toLong() - 3) }
        val today = sun.plusDays(t.toLong())
        val after = PromiseSwitch.weekAfter(days, sun.plusDays(start.toLong()), done, today)
        m("switch $days $start $t $mask", listOf(after, PromiseSwitch.opensLock(today in done, after), PromiseSwitch.carried(done, today), PromiseSwitch.goalStart(sun.plusDays(start.toLong()), today)))
    }
}

fun layoutScenario() {
    val crests = listOf(252, 253, 260, 264, 280, 300, 312, 340, 400)
    for (w in 280..1200) {
        val c = CollectionSprig.widths(w); val r = ReadySprig.widths(w)
        m("widths $w", listOf(c, r, HomeSprig.compactWidths(w), HomeSprig.homeWidths(w), SettingsSky.titleWidthDp(w)))
        for (crest in crests) {
            m("collection $w $crest", listOf(CollectionSprig.sprigTopDp(crest, c.sprigDp, w)) + listOf(150, 163, 178, 200).map { CollectionSprig.sprigTopDp(crest, it, w) })
            m("ready $w $crest", listOf(ReadySprig.sprigTopDp(crest, r.sprigDp, w)) + listOf(140, 163, 190).map { ReadySprig.sprigTopDp(crest, it, w) })
            m("settings $w $crest", SettingsSky.sprigTopDp(crest - 110, w))
        }
    }
    for (crest in listOf(156, 170, 200)) for (total in 0..14) for (done in -1..total + 1) m("homeTop $crest $done $total", HomeSprig.homeTopDp(crest, done, total))
    for (crest in listOf(232, 250, 300)) for (sprig in listOf(150, 166, 180)) m("lockTop $crest $sprig", listOf(LockSprig.topDp(crest, true, sprig), LockSprig.topDp(crest, false, sprig), LockSprig.topDp(crest, false)))
    for (w in listOf(100, 320, 360, 375, 390, 393, 402, 412, 430, 440, 600)) for (h in 480..1000 step 4)
        for (tb in listOf(100, 112, 124, 160, 200, 260)) for (below in listOf(300, 380, 420, 470, 492)) for (kept in listOf(false, true)) {
            if (w >= RecapSprig.SIZE_MIN_DP) m("recap $w $h $tb $below $kept", RecapSprig.spot(w, h, tb, below, kept))
        }
    for (w in 300..460) for (h in listOf(568, 592, 640, 667, 740, 780, 844, 915, 932)) for (tb in listOf(120, 132, 168, 220, 300)) for (b in listOf(44, 52, 64, 88, 120))
        m("break $w $h $tb $b", BreakSprig.spot(w, h, tb, b))
    for (w in 300..500) for (h in listOf(480f, 568f, 592f, 640f, 667f, 736f, 780f, 812f, 844f, 852f, 874f, 896f, 915f, 926f, 932f, 956f))
        for (tb in listOf(200f, 247.5f, 271f, 320f, 360.33f, 460f)) for (b in listOf(96f, 110f, 128.5f, 160f))
            m("welcome $w $h $tb $b", WelcomeLayout.spec(w.toFloat(), h, tb, b))
    for (d in listOf(260, 280)) for (h in 400..1000 step 20) for (rest in listOf(300, 420, 520, 700)) for (w in listOf(100, 320, 390)) m("fit $d $h $rest $w", MomentFit.sprigDp(d, h, rest, w))
}

fun smallSweeps() {
    for (minute in -60..1500) m("sliderIndex $minute", listOf(NightSliders.fromIndex(minute), NightSliders.untilIndex(minute)))
    for (i in -3..30) m("sliderAt $i", listOf(NightSliders.fromAt(i), NightSliders.untilAt(i)))
    for (from in 0 until 1440 step 15) for (until in 0 until 1440 step 15) {
        m("night $from $until", listOf(NightWindow.lengthMinutes(from, until), NightWindow.isValid(from, until), NightWindow.error(from, until)))
    }
    for (a in 0 until 1440 step 90) for (b in 0 until 1440 step 90) for (c in 0 until 1440 step 90) for (d in 0 until 1440 step 90) m("covers $a $b $c $d", NightWindow.covers(a, b, c, d))
    val rnd = Lcg(7)
    for (i in 0 until 30000) {
        val a = rnd.next(1440); val b = rnd.next(1440); val c = rnd.next(1440); val d = rnd.next(1440)
        m("covers $a $b $c $d", NightWindow.covers(a, b, c, d))
        val w = NightSetting(rnd.next(2) == 0, a, b)
        m("nightEdit $i", listOf(NightEdit.switch(w, rnd.next(2) == 0), NightEdit.start(w, c), NightEdit.end(w, d), NightSliders.pickFrom(w, c), NightSliders.pickUntil(w, d)))
    }
    for (f in 0..NightSliders.FROM_STEPS) for (u in 0..NightSliders.UNTIL_STEPS) {
        val a = NightSliders.pickUntil(NightSliders.pickFrom(NightSetting(), NightSliders.fromAt(f)), NightSliders.untilAt(u))
        m("sliders $f $u", listOf(a, NightCopy.shutdownSentence(a.fromMinute, a.untilMinute), NightCopy.startSentence(a.fromMinute, a.untilMinute), NightCopy.big(a.fromMinute)))
    }
    for (from in 0..1500 step 30) for (due in 0..1500 step 30) {
        val w = LockWindowRules.normalize(from, due)
        m("window $from $due", listOf(w, LockWindowRules.fromEarlier(w), LockWindowRules.fromLater(w), LockWindowRules.dueEarlier(w), LockWindowRules.dueLater(w),
            LockWindowRules.canFromEarlier(w), LockWindowRules.canFromLater(w), LockWindowRules.canDueEarlier(w), LockWindowRules.canDueLater(w), OnboardingCopy.ruleSentence(w.fromMinute, w.dueMinute)))
    }
    for (minute in -100..1500) m("minute $minute", listOf(minute.minuteOfDayLabel(), LockWindowRules.barFraction(minute), OnboardingCopy.time(minute), SettingsCopy.time(minute), SettingsCopy.nightTime(minute), NightCopy.inSentence(minute), LockCopy.nightLine(minute), NightNotice.text(minute)))
    for (elapsed in -5..65000 step 37) for (total in listOf(60, 0, 10)) m("countdown $elapsed $total", listOf(BreakCountdown.secondsLeft(1000, 1000L + elapsed, total), BreakCountdown.untilNextTickMs(1000, 1000L + elapsed), BreakCountdown.secondsWaited(1000, 1000L + elapsed)))
    for (s in -1..125) m("clock $s", listOf(BreakCountdown.clock(s), BreakFade.saturation(s), BreakFade.voiceAlpha(s), BreakFade.saturation(s, 0), BreakCopy.clockLabel(s), BreakCopy.unlockLabel(s, 15)))
    for (total in -1..13) for (done in -1..14) for (kept in listOf(false, true)) m("headline $total $done $kept", HomeCopy.headline(total, done, kept))
    for (n in -5..3000) m("duration $n", ReminderCopy.duration(n))
    for (n in -3..130) m("pill $n", listOf(CollectionCopy.nextPill(n), CollectionCopy.day(n), EvolveCopy.kept(n), SprigForm.forStreak(maxOf(n, 0))))
    var d = LocalDate.of(2019, 12, 20)
    val end = LocalDate.of(2032, 1, 15)
    while (!d.isAfter(end)) {
        m("day $d", listOf(StreakRules.weekKey(d), WeeklyGoalRules.weekStart(d), WeeklyGoalRules.weekEnd(d), WeeklyGoalRules.remaining(d), SettingsCopy.date(d), d.dayOfWeek, d.toEpochDay()))
        d = d.plusDays(1)
    }
    val base = LocalDate.of(2026, 11, 25)
    for (last in listOf<Int?>(null, -500, -401, -400, -399, -30, -3, -2, -1, 0, 1)) for (y in listOf(-5, -1, 0, 1)) for (first in listOf(-450, -10, -1, 0, 2)) {
        val r = RolloverEngine.pendingDates(last?.let { base.plusDays(it.toLong()) }, base.plusDays(y.toLong()), base.plusDays(first.toLong()))
        m("pending $last $y $first", listOf(r.size, r.firstOrNull(), r.lastOrNull()))
    }
}

fun rolloverChain() {
    val rnd = Lcg(2026)
    var state = SprigState()
    var date = LocalDate.of(2026, 1, 1)
    val recent = mutableListOf<RolloverEngine.Output>()
    val names = listOf("Exercise", "Read", "Study")
    for (i in 0 until 8000) {
        val total = if (rnd.next(40) == 0) 0 else 1 + rnd.next(4)
        val good = rnd.next(100) < 96
        val done = if (good) total else rnd.next(total + 1)
        val beforeDue = if (good || rnd.next(2) == 0) done else rnd.next(done + 1)
        val breaks = if (rnd.next(12) == 0) 1 + rnd.next(5) else 0
        val weeklyDue = if (rnd.next(4) == 0) 1 + rnd.next(2) else 0
        val weeklyDone = if (good || rnd.next(3) > 0) weeklyDue else rnd.next(weeklyDue + 1)
        val input = RolloverEngine.DayInput(
            date, done, beforeDue, total, rnd.next(10) * 600_000L, breaks, writtenOff = breaks >= 4, unprotected = rnd.next(25) == 0,
            weeklyDue = weeklyDue, weeklyDoneBeforeDue = weeklyDone, weeklyMissed = names.take(weeklyDue - weeklyDone),
        )
        // The level is granted on the day itself, and sometimes taken back by an undo.
        state = LevelRules.grantForDay(state, date.toString(), input.allDone)
        if (rnd.next(15) == 0) state = LevelRules.revokeForDay(state, date.toString())
        if (breaks > 0) state = state.copy(level = LevelRules.down(state.level), wilted = true)
        val out = RolloverEngine.rollover(state, input)
        state = out.state
        m("roll $i", out)
        val s = out.summary
        val o = RecapOutcome.of(s.countedForStreak, s.unprotected, s.writtenOff, s.shieldConsumed, s.habitsDone, s.habitsTotal, s.weeklyMissed.isNotEmpty())
        m("recap $i", listOf(o, RecapCopy.headline(o), RecapCopy.line(o, s.streakEnd, s.streakReset, s.weeklyMissed), RecapCopy.pose(o), SettingsCopy.outcome(o), WeeklyMissedCopy.historyLine(s.weeklyMissed), out.state.form))
        recent += out
        if (recent.size == 1 + rnd.next(6)) { m("recapDay $i", RolloverEngine.recapDayFor(recent).summary.date); recent.clear() }
        date = date.plusDays(1L + if (rnd.next(30) == 0) rnd.next(3) else 0)
    }
}

fun unicodeScenario() {
    val cps = (0..0xFFFF).filter { it !in 0xD800..0xDFFF } + listOf(0x1F600, 0x10400, 0x10428, 0x1E900, 0x1E922, 0x1D7CE)
    val x27 = "x".repeat(27)
    for (cp in cps) {
        val s = String(Character.toChars(cp))
        val hex = Integer.toHexString(cp).uppercase()
        m("uni $hex", listOf(
            WeeklyLockCopy.inSentence(s + "bc"),
            WeeklyLockCopy.inSentence("A" + s + "c"),
            PromiseDraft(s + "x").name,
            HabitDraft("a$s").name,
            LockCopy.appName(s),
            HabitIconRules.forName("run" + s + "read"),
            PromiseRules.fresh(listOf("Exerc" + s + "se"), null).name,
            WeeklyMissedCopy.read("a" + s + "b\n" + s),
            PromiseDraft("").withActivity(x27 + s + "yz").activity,
            HomeCopy.habitDetail(3, s + "km" + s),
        ))
    }
}

fun zoneScenario() {
    val days = listOf("2026-03-08", "2026-03-29", "2026-04-05", "2026-09-27", "2026-10-04", "2026-10-25", "2026-11-01", "2026-11-25", "2027-03-14", "2027-03-28", "2027-04-04", "2026-06-15")
    for ((zi, zn) in ZONES.withIndex()) {
        val zone = ZoneId.of(zn)
        for (ds in days) {
            val d = LocalDate.parse(ds)
            for (minute in 0 until 1440 step 5) {
                val inst = GiveUpTime.instantFor(d, 0, minute, zone)
                val back = inst.atZone(zone).toLocalDateTime()
                m("zone $zi $ds $minute", listOf(inst, back.toLocalDate(), back.hour * 60 + back.minute, LockWindowStart.instantFor(d.atTime(minute / 60, minute % 60), 90, zone)))
            }
        }
    }
    // Instants walked through each change, read back as local time.
    for ((zi, zn) in ZONES.withIndex()) {
        val zone = ZoneId.of(zn)
        for (ds in days) {
            val start = LocalDate.parse(ds).atStartOfDay(ZoneId.of("UTC")).toInstant().toEpochMilli() - 14 * 3_600_000L
            for (k in 0 until 200) {
                val inst = Instant.ofEpochMilli(start + k * 900_000L)
                val l = inst.atZone(zone).toLocalDateTime()
                m("local $zi $ds $k", listOf(l.toLocalDate(), l.hour * 60 + l.minute, l.second))
            }
        }
    }
}
