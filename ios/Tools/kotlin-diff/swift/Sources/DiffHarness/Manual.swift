// Mirrors kt/Manual.kt line for line.
import Foundation
import KeptCore

struct Lcg {
    var s: UInt64
    mutating func next(_ n: Int) -> Int {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Int((s >> 33) % UInt64(n))
    }
}

func manualSamples() {
    S_PetalShower = [MomentMotion.shower, RecapMotion.shower]
    S_PetalShower_Petal = Array(MomentMotion.shower.petals.prefix(6)) + Array(RecapMotion.shower.petals.prefix(6))
}

let PKGS = ["com.instagram.android", "com.spotify.music", "com.google.android.dialer", "com.android.chrome", "com.zenai.kept", "com.android.settings", "", " ", "android", "com.newly.installed"]

func manualScenarios() {
    conformances()
    propertyAccess()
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

func closuresScenario() {
    let hard = Allowlist.build(["com.spotify.music", " ", ""])
    emit("pickable strings", Allowlist.pickable(items: PKGS, packageOf: { $0 }, hard: hard))
    emit("pickable pairs", Allowlist.pickable(items: Array(PKGS.enumerated()), packageOf: { $0.element }, hard: hard).map { $0.offset })
    var rnd = Lcg(s: 42)
    let kinds = GapEvidence.Kind.allCases
    let pkgs: [String?] = [nil, "com.zenai.kept", "com.instagram.android", "com.spotify.music", "com.android.settings"]
    for i in 0..<4000 {
        let n = rnd.next(13)
        var events: [GapEvidence.Event] = []
        for _ in 0..<n {
            let kind = kinds[rnd.next(kinds.count)]
            let at = rnd.next(8) * 1000
            let pkg = pkgs[rnd.next(pkgs.count)]
            events.append(GapEvidence.Event(kind: kind, atMillis: at, packageName: pkg))
        }
        emit("fold \(i)", GapEvidence.fold(events: events, ownPackage: "com.zenai.kept", isProtected: { $0 == "com.instagram.android" }))
    }
    for t in [-0.5, 0, 0.05, 0.1, 0.25, 0.49, 0.5, 0.51, 0.75, 0.9, 1, 1.2] {
        emit("knob linear \(t)", RecapMotion.knobScale(t: t, ease: { $0 }))
        emit("knob square \(t)", RecapMotion.knobScale(t: t, ease: { $0 * $0 }))
    }
}

func orderedScenario() {
    var rnd = Lcg(s: 99)
    for i in 0..<4000 {
        let n = rnd.next(9)
        var items: [PromiseItem] = []
        for k in 0..<n {
            let id = 1 + rnd.next(3), weekly = rnd.next(2) == 0, order = rnd.next(3)
            items.append(PromiseItem(id: id, days: weekly ? 3 : nil, title: "t\(k)", iconKey: "write", amount: "a", order: order))
        }
        emit("ordered \(i)", PromiseList.ordered(items).map { $0.title + ":" + $0.key + ":" + $0.chip })
    }
}

func progressScenario() {
    for streak in -2...130 {
        for grows in [false, true] {
            let p = RecapProgress.of(streak: streak, grows: grows)
            emit("progress \(streak) \(grows)", p)
            if case .toward(let t) = p { emit("daysLeft \(streak) \(grows)", t.daysLeft) }
        }
    }
}

func weekScenario() {
    let sun = LocalDate.of(2026, 11, 22)
    let effs = [-21, -7, -1, 0, 1, 2, 3, 4, 5, 6, 7, 9]
    let todays = [0, 1, 2, 3, 4, 5, 6, 7, 10]
    for dpw in 1...7 { for eff in effs { for t in todays { for mask in 0..<128 {
        let goal = WeeklyGoalRules.Goal(daysPerWeek: dpw, effectiveFrom: sun.plusDays(eff))
        let sessions = Set((0..<7).filter { mask & (1 << $0) != 0 }.map { sun.plusDays($0) })
        let today = sun.plusDays(t)
        let w = WeeklyGoalRules.week(goal: goal, sessionDates: sessions, today: today)
        let key = "\(dpw) \(eff) \(t) \(mask)"
        emit("week \(key)", w)
        emit("card \(key)", WeeklyCard.of(activity: "Exercise", week: w, lockEndedToday: mask % 2 == 0, goalTarget: mask % 3 == 0 ? "30\u{00A0}min" : nil, daysPerWeek: mask % 5 == 0 ? nil : dpw))
        emit("lock \(key)", WeeklyLockScreen.of(activity: "Tidy room", week: w, daysPerWeek: dpw, goalTarget: mask % 3 == 0 ? nil : "1\u{00A0}time"))
        emit("notice \(key)", [MustDoNotice.title(activity: "Exercise", done: w.done, target: w.target), MustDoNotice.body(remaining: w.remaining, needed: w.needed)])
        if t < 7 {
            let logged = Dictionary(uniqueKeysWithValues: sessions.map { ($0, (($0.toEpochDay() - sun.toEpochDay()) * 1000)) })
            let goals = [
                WeeklyDay.Goal(title: "Exercise", daysPerWeek: dpw, effectiveFrom: goal.effectiveFrom, sessions: logged),
                WeeklyDay.Goal(title: "Read", daysPerWeek: 7, effectiveFrom: sun.minusDays(30), sessions: logged),
            ]
            emit("outcome \(key)", WeeklyDay.outcome(goals: goals, date: today, dueMillis: 3500))
        }
    } } } }
    for days in 1...7 { for start in [-40, -3, 0, 2, 4, 9] { for t in 0...6 { for mask in stride(from: 0, to: 1024, by: 7) {
        let done = (0..<10).filter { mask & (1 << $0) != 0 }.map { sun.plusDays($0 - 3) }
        let today = sun.plusDays(t)
        let after = PromiseSwitch.weekAfter(days: days, habitStart: sun.plusDays(start), done: done, today: today)
        let all: [Any] = [after, PromiseSwitch.opensLock(doneToday: done.contains(today), after: after), PromiseSwitch.carried(done: done, today: today), PromiseSwitch.goalStart(habitStart: sun.plusDays(start), today: today)]
        emit("switch \(days) \(start) \(t) \(mask)", all)
    } } } }
}

func layoutScenario() {
    let crests = [252, 253, 260, 264, 280, 300, 312, 340, 400]
    for w in 280...1200 {
        let c = CollectionSprig.widths(w), r = ReadySprig.widths(w)
        let all: [Any] = [c, r, HomeSprig.compactWidths(w), HomeSprig.homeWidths(w), SettingsSky.titleWidthDp(w)]
        emit("widths \(w)", all)
        for crest in crests {
            emit("collection \(w) \(crest)", [CollectionSprig.sprigTopDp(crestDp: crest, sprigDp: c.sprigDp, screenDp: w)] + [150, 163, 178, 200].map { CollectionSprig.sprigTopDp(crestDp: crest, sprigDp: $0, screenDp: w) })
            emit("ready \(w) \(crest)", [ReadySprig.sprigTopDp(crestDp: crest, sprigDp: r.sprigDp, screenDp: w)] + [140, 163, 190].map { ReadySprig.sprigTopDp(crestDp: crest, sprigDp: $0, screenDp: w) })
            emit("settings \(w) \(crest)", SettingsSky.sprigTopDp(crestDp: crest - 110, screenDp: w))
        }
    }
    for crest in [156, 170, 200] { for total in 0...14 { for done in -1...(total + 1) {
        emit("homeTop \(crest) \(done) \(total)", HomeSprig.homeTopDp(crestDp: crest, done: done, total: total))
    } } }
    for crest in [232, 250, 300] { for sprig in [150, 166, 180] {
        emit("lockTop \(crest) \(sprig)", [LockSprig.topDp(crestDp: crest, open: true, sprigDp: sprig), LockSprig.topDp(crestDp: crest, open: false, sprigDp: sprig), LockSprig.topDp(crestDp: crest, open: false)])
    } }
    for w in [100, 320, 360, 375, 390, 393, 402, 412, 430, 440, 600] { for h in stride(from: 480, through: 1000, by: 4) {
        for tb in [100, 112, 124, 160, 200, 260] { for below in [300, 380, 420, 470, 492] { for kept in [false, true] {
            if w >= RecapSprig.sizeMinDp { emit("recap \(w) \(h) \(tb) \(below) \(kept)", RecapSprig.spot(widthDp: w, heightDp: h, textBottomDp: tb, belowCrestDp: below, kept: kept)) }
        } } }
    } }
    for w in 300...460 { for h in [568, 592, 640, 667, 740, 780, 844, 915, 932] { for tb in [120, 132, 168, 220, 300] { for b in [44, 52, 64, 88, 120] {
        emit("break \(w) \(h) \(tb) \(b)", BreakSprig.spot(widthDp: w, heightDp: h, textBottomDp: tb, bubbleHeightDp: b))
    } } } }
    for w in 300...500 { for h in [480.0, 568, 592, 640, 667, 736, 780, 812, 844, 852, 874, 896, 915, 926, 932, 956] {
        for tb in [200.0, 247.5, 271, 320, 360.33, 460] { for b in [96.0, 110, 128.5, 160] {
            emit("welcome \(w) \(h) \(tb) \(b)", WelcomeLayout.spec(screenW: Double(w), screenH: h, textBottomDp: tb, buttonsDp: b))
        } }
    } }
    for d in [260, 280] { for h in stride(from: 400, through: 1000, by: 20) { for rest in [300, 420, 520, 700] { for w in [100, 320, 390] {
        emit("fit \(d) \(h) \(rest) \(w)", MomentFit.sprigDp(designDp: d, heightDp: h, restDp: rest, widthDp: w))
    } } } }
}

func smallSweeps() {
    for minute in -60...1500 { emit("sliderIndex \(minute)", [NightSliders.fromIndex(minute), NightSliders.untilIndex(minute)]) }
    for i in -3...30 { emit("sliderAt \(i)", [NightSliders.fromAt(i), NightSliders.untilAt(i)]) }
    for from in stride(from: 0, to: 1440, by: 15) { for until in stride(from: 0, to: 1440, by: 15) {
        let all: [Any] = [NightWindow.lengthMinutes(from: from, until: until), NightWindow.isValid(from: from, until: until), NightWindow.error(from: from, until: until) as Any]
        emit("night \(from) \(until)", all)
    } }
    for a in stride(from: 0, to: 1440, by: 90) { for b in stride(from: 0, to: 1440, by: 90) { for c in stride(from: 0, to: 1440, by: 90) { for d in stride(from: 0, to: 1440, by: 90) {
        emit("covers \(a) \(b) \(c) \(d)", NightWindow.covers(newFrom: a, newUntil: b, oldFrom: c, oldUntil: d))
    } } } }
    var rnd = Lcg(s: 7)
    for i in 0..<30000 {
        let a = rnd.next(1440), b = rnd.next(1440), c = rnd.next(1440), d = rnd.next(1440)
        emit("covers \(a) \(b) \(c) \(d)", NightWindow.covers(newFrom: a, newUntil: b, oldFrom: c, oldUntil: d))
        let w = NightSetting(enabled: rnd.next(2) == 0, fromMinute: a, untilMinute: b)
        let sw = NightEdit.switch(current: w, on: rnd.next(2) == 0)
        let all: [Any] = [sw as Any, NightEdit.start(current: w, picked: c) as Any, NightEdit.end(current: w, picked: d) as Any, NightSliders.pickFrom(w: w, from: c), NightSliders.pickUntil(w: w, until: d)]
        emit("nightEdit \(i)", all)
    }
    for f in 0...NightSliders.fromSteps { for u in 0...NightSliders.untilSteps {
        let a = NightSliders.pickUntil(w: NightSliders.pickFrom(w: NightSetting(), from: NightSliders.fromAt(f)), until: NightSliders.untilAt(u))
        let all: [Any] = [a, NightCopy.shutdownSentence(from: a.fromMinute, until: a.untilMinute), NightCopy.startSentence(from: a.fromMinute, until: a.untilMinute), NightCopy.big(a.fromMinute)]
        emit("sliders \(f) \(u)", all)
    } }
    for from in stride(from: 0, through: 1500, by: 30) { for due in stride(from: 0, through: 1500, by: 30) {
        let w = LockWindowRules.normalize(fromMinute: from, dueMinute: due)
        let all: [Any] = [w, LockWindowRules.fromEarlier(w), LockWindowRules.fromLater(w), LockWindowRules.dueEarlier(w), LockWindowRules.dueLater(w),
            LockWindowRules.canFromEarlier(w), LockWindowRules.canFromLater(w), LockWindowRules.canDueEarlier(w), LockWindowRules.canDueLater(w), OnboardingCopy.ruleSentence(fromMinute: w.fromMinute, dueMinute: w.dueMinute)]
        emit("window \(from) \(due)", all)
    } }
    for minute in -100...1500 {
        let all: [Any] = [minute.minuteOfDayLabel(), LockWindowRules.barFraction(minute), OnboardingCopy.time(minute), SettingsCopy.time(minute), SettingsCopy.nightTime(minute), NightCopy.inSentence(minute), LockCopy.nightLine(minute), NightNotice.text(minute)]
        emit("minute \(minute)", all)
    }
    for elapsed in stride(from: -5, through: 65000, by: 37) { for total in [60, 0, 10] {
        emit("countdown \(elapsed) \(total)", [BreakCountdown.secondsLeft(startedAtMs: 1000, nowMs: 1000 + elapsed, total: total), BreakCountdown.untilNextTickMs(startedAtMs: 1000, nowMs: 1000 + elapsed), BreakCountdown.secondsWaited(startedAtMs: 1000, nowMs: 1000 + elapsed)])
    } }
    for s in -1...125 {
        let all: [Any] = [BreakCountdown.clock(s), BreakFade.saturation(secondsLeft: s), BreakFade.voiceAlpha(secondsLeft: s), BreakFade.saturation(secondsLeft: s, total: 0), BreakCopy.clockLabel(s), BreakCopy.unlockLabel(secondsLeft: s, minutes: 15)]
        emit("clock \(s)", all)
    }
    for total in -1...13 { for done in -1...14 { for kept in [false, true] { emit("headline \(total) \(done) \(kept)", HomeCopy.headline(total: total, done: done, keptOnTime: kept)) } } }
    for n in -5...3000 { emit("duration \(n)", ReminderCopy.duration(n)) }
    for n in -3...130 {
        let all: [Any] = [CollectionCopy.nextPill(n), CollectionCopy.day(n), EvolveCopy.kept(n), SprigForm.forStreak(max(n, 0))]
        emit("pill \(n)", all)
    }
    var d = LocalDate.of(2019, 12, 20)
    let end = LocalDate.of(2032, 1, 15)
    while !d.isAfter(end) {
        let all: [Any] = [StreakRules.weekKey(d), WeeklyGoalRules.weekStart(d), WeeklyGoalRules.weekEnd(d), WeeklyGoalRules.remaining(d), SettingsCopy.date(d), d.dayOfWeek, d.toEpochDay()]
        emit("day \(d)", all)
        d = d.plusDays(1)
    }
    let base = LocalDate.of(2026, 11, 25)
    let lasts: [Int?] = [nil, -500, -401, -400, -399, -30, -3, -2, -1, 0, 1]
    for last in lasts { for y in [-5, -1, 0, 1] { for first in [-450, -10, -1, 0, 2] {
        let r = RolloverEngine.pendingDates(lastRolloverDate: last.map { base.plusDays($0) }, yesterday: base.plusDays(y), firstUseDate: base.plusDays(first))
        let all: [Any] = [r.count, r.first as Any, r.last as Any]
        emit("pending \(last.map(String.init) ?? "null") \(y) \(first)", all)
    } } }
}

func rolloverChain() {
    var rnd = Lcg(s: 2026)
    var state = SprigState()
    var date = LocalDate.of(2026, 1, 1)
    var recent: [RolloverEngine.Output] = []
    let names = ["Exercise", "Read", "Study"]
    for i in 0..<8000 {
        let total = rnd.next(40) == 0 ? 0 : 1 + rnd.next(4)
        let good = rnd.next(100) < 96
        let done = good ? total : rnd.next(total + 1)
        let beforeDue = (good || rnd.next(2) == 0) ? done : rnd.next(done + 1)
        let breaks = rnd.next(12) == 0 ? 1 + rnd.next(5) : 0
        let weeklyDue = rnd.next(4) == 0 ? 1 + rnd.next(2) : 0
        let weeklyDone = (good || rnd.next(3) > 0) ? weeklyDue : rnd.next(weeklyDue + 1)
        let locked = rnd.next(10) * 600_000
        let unprotected = rnd.next(25) == 0
        let input = RolloverEngine.DayInput(
            date: date, habitsDone: done, habitsDoneBeforeDue: beforeDue, habitsTotal: total, lockedMillis: locked, breaksUsed: breaks,
            writtenOff: breaks >= 4, unprotected: unprotected,
            weeklyDue: weeklyDue, weeklyDoneBeforeDue: weeklyDone, weeklyMissed: Array(names.prefix(weeklyDue - weeklyDone))
        )
        state = LevelRules.grantForDay(state: state, today: date.description, allDoneOnTime: input.allDone)
        if rnd.next(15) == 0 { state = LevelRules.revokeForDay(state: state, today: date.description) }
        if breaks > 0 { state.level = LevelRules.down(state.level); state.wilted = true }
        let out = RolloverEngine.rollover(state: state, input: input)
        state = out.state
        emit("roll \(i)", out)
        let s = out.summary
        let o = RecapOutcome.of(counted: s.countedForStreak, unprotected: s.unprotected, writtenOff: s.writtenOff, shieldConsumed: s.shieldConsumed, habitsDone: s.habitsDone, habitsTotal: s.habitsTotal, weeklyMissed: !s.weeklyMissed.isEmpty)
        let all: [Any] = [o, RecapCopy.headline(o), RecapCopy.line(o: o, streak: s.streakEnd, reset: s.streakReset, weeklyMissed: s.weeklyMissed), RecapCopy.pose(o), SettingsCopy.outcome(o), WeeklyMissedCopy.historyLine(s.weeklyMissed), out.state.form]
        emit("recap \(i)", all)
        recent.append(out)
        if recent.count == 1 + rnd.next(6) { emit("recapDay \(i)", RolloverEngine.recapDayFor(recent).summary.date); recent.removeAll() }
        date = date.plusDays(1 + (rnd.next(30) == 0 ? rnd.next(3) : 0))
    }
}

func unicodeScenario() {
    let cps = (0...0xFFFF).filter { !(0xD800...0xDFFF).contains($0) } + [0x1F600, 0x10400, 0x10428, 0x1E900, 0x1E922, 0x1D7CE]
    let x27 = String(repeating: "x", count: 27)
    for cp in cps {
        let s = String(Unicode.Scalar(UInt32(cp))!)
        let hex = String(cp, radix: 16, uppercase: true)
        let all: [Any] = [
            WeeklyLockCopy.inSentence(s + "bc"),
            WeeklyLockCopy.inSentence("A" + s + "c"),
            PromiseDraft(activity: s + "x").name,
            HabitDraft(title: "a" + s).name,
            LockCopy.appName(s),
            HabitIconRules.forName("run" + s + "read"),
            PromiseRules.fresh(taken: ["Exerc" + s + "se"], days: nil).name,
            WeeklyMissedCopy.read("a" + s + "b\n" + s),
            PromiseDraft(activity: "").withActivity(x27 + s + "yz").activity,
            HomeCopy.habitDetail(target: 3, unit: s + "km" + s),
        ]
        emit("uni \(hex)", all)
    }
}

func zoneScenario() {
    let days = ["2026-03-08", "2026-03-29", "2026-04-05", "2026-09-27", "2026-10-04", "2026-10-25", "2026-11-01", "2026-11-25", "2027-03-14", "2027-03-28", "2027-04-04", "2026-06-15"]
    for (zi, zone) in zones.enumerated() {
        for ds in days {
            let d = LocalDate.parse(ds)!
            for minute in stride(from: 0, to: 1440, by: 5) {
                let inst = GiveUpTime.instantFor(date: d, lockFromMinute: 0, dueMinute: minute, zone: zone)
                let back = inst.toLocalDateTime(zone: zone)
                let all: [Any] = [inst, back.toLocalDate(), back.time.hour * 60 + back.time.minute, LockWindowStart.instantFor(nowLocal: d.atTime(minute / 60, minute % 60), lockFromMinute: 90, zone: zone)]
                emit("zone \(zi) \(ds) \(minute)", all)
            }
        }
    }
    for (zi, zone) in zones.enumerated() {
        for ds in days {
            let start = LocalDate.parse(ds)!.toEpochDay() * 86_400_000 - 14 * 3_600_000
            for k in 0..<200 {
                let inst = Instant.ofEpochMilli(start + k * 900_000)
                let l = inst.toLocalDateTime(zone: zone)
                let all: [Any] = [l.toLocalDate(), l.time.hour * 60 + l.time.minute, l.time.second]
                emit("local \(zi) \(ds) \(k)", all)
            }
        }
    }
}
