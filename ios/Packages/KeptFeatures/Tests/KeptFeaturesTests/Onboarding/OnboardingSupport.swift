import CoreGraphics
import Foundation
import KeptAccount
import KeptAnalytics
import KeptCore
import KeptData
import os
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

// What the onboarding tests share that is not in the Android fixtures: onboarding driven the way
// the Android tests tap it, a recorder for what it reports, and a store with seams that count.

/// What onboarding reported, in order: events and screen views, each with its properties.
final class OnboardingAnalyticsRecorder: Analytics {
    struct Sent: Equatable {
        var name: String
        var properties: [String: AnalyticsScalar]
    }

    private let sent = OSAllocatedUnfairLock<(events: [Sent], screens: [Sent])>(initialState: ([], []))

    let enabled = true

    func capture(event: String, properties: [String: any AnalyticsValue]) {
        sent.withLock { $0.events.append(Sent(name: event, properties: properties.mapValues(\.analyticsScalar))) }
    }

    func screen(name: String, properties: [String: any AnalyticsValue]) {
        sent.withLock { $0.screens.append(Sent(name: name, properties: properties.mapValues(\.analyticsScalar))) }
    }

    func register(key: String, value: any AnalyticsValue) {}
    func restore(_ enabled: Bool) {}
    func setEnabled(_ enabled: Bool) {}

    var events: [Sent] { sent.withLock { $0.events } }
    var screens: [Sent] { sent.withLock { $0.screens } }
}

/// An in-memory store on a clock the test sets (UTC), with an account layer and permissions the
/// test steers and seams that count what stands in for Android's service start and workers.
@MainActor
final class OnboardingWorld {
    let clock: TestClock
    let analytics = OnboardingAnalyticsRecorder()
    let accounts: SettingsFakeAccounts
    let permissions = SettingsFakePermissions()
    let seams = SettingsSeams()
    let deps: Dependencies

    /// `day` and `hhmm` are the local date and time, in GMT: `OnboardingWorld("2026-11-23", "09:00")`.
    init(_ day: String, _ hhmm: String, account: AccountState = .signedOut) throws {
        clock = TestClock(SettingsWorld.at(day, hhmm))
        accounts = SettingsFakeAccounts(account)
        deps = Dependencies(
            graph: KeptGraph(database: try .inMemory(), time: clock.time), analytics: analytics, accounts: accounts,
            permissions: permissions, lockControl: seams, reminders: seams
        )
    }

    var database: KeptDatabase { deps.graph.database }

    func settings() async throws -> KeptData.Settings { try await deps.prefs.currentSettings() }
    func habits() async throws -> [HabitEntity] { try await database.habitDao().active() }
    func habitTitles() async throws -> [String] { try await habits().map(\.title) }
    func goals() async throws -> [WeeklyGoalEntity] { try await database.weeklyGoalDao().active() }

    /// Waits until `done`. It gives up after 4,000 looks rather than after a time: the render tests
    /// hold the main actor for seconds at a stretch, and a clock would run out while this test was
    /// only waiting its turn.
    func await(_ what: String, sourceLocation: SourceLocation = #_sourceLocation, _ done: () async throws -> Bool) async rethrows {
        for _ in 0..<4_000 {
            if try await done() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("timed out waiting for \(what)", sourceLocation: sourceLocation)
    }
}

/// Onboarding as the Android behaviour tests show it: the welcome screen and steps 1 to 4 wired
/// to `OnboardingFlow` the way the screen wires them to the view model (the later steps are only a
/// step number). Where an Android test taps a node, the test here calls what that tap calls, on
/// the step built from the state as it is now, and only if the control is one that takes a tap.
@MainActor
final class OnboardingDriver {
    private(set) var latest: OnboardingState {
        didSet { if latest.promise == nil { page = nil } }
    }

    /// What the fake account layer answers, and how often it was asked (#193).
    var signInAnswer: SignInResult = .success
    private(set) var signInCalls = 0

    /// The promise page that is open, kept while it is: keyed by the habit it opened for, so
    /// another habit's promise starts fresh.
    private var page: (key: String, driver: PromiseDriver)?

    init(_ initial: OnboardingState = OnboardingState()) {
        latest = initial
    }

    enum Shown {
        case welcome(WelcomeStep)
        case account(AccountStep)
        case promise(PromiseDriver)
        case habits(HabitsStep)
        case lockWindow(LockWindowStep)
        case shutdown(ShutdownStep)
        /// A step past the fourth: the Android tests show its number only.
        case later(Int)
    }

    /// The screen for the state as it is now.
    var shown: Shown {
        let s = latest
        switch s.step {
        case OnboardingStep.welcome:
            return .welcome(WelcomeStep(onStart: { self.latest = OnboardingFlow.next(self.latest) }))
        case OnboardingStep.account:
            return .account(AccountStep(
                signIn: s.signIn,
                signedInAs: nil,
                onSignIn: {
                    self.signInCalls += 1
                    self.latest = OnboardingFlow.signInFinished(s: OnboardingFlow.startSignIn(self.latest), r: self.signInAnswer)
                },
                onBack: { self.latest = OnboardingFlow.back(self.latest) },
                onContinue: { self.latest = OnboardingFlow.next(self.latest) },
                onSkip: { self.latest = OnboardingFlow.skipAccount(self.latest) }
            ))
        case OnboardingStep.habits:
            if let promise = s.promise {
                let key = promise.title ?? "new"
                if let page, page.key == key { return .promise(page.driver) }
                let driver = PromiseDriver(
                    initial: promise.draft, limits: s.promiseLimits, taken: s.promiseTaken,
                    onDone: { d, saved in
                        self.latest = OnboardingFlow.promiseDone(s: self.latest, d: d)
                        saved()
                    },
                    onClose: { self.latest = OnboardingFlow.closePromise(self.latest) }
                )
                page = (key, driver)
                return .promise(driver)
            }
            return .habits(HabitsStep(
                s: s,
                onToggle: { self.latest = OnboardingFlow.toggle(s: self.latest, t: $0) },
                onCadence: { self.latest = OnboardingFlow.openPromise(s: self.latest, title: $0) },
                onAddOwn: { self.latest = OnboardingFlow.openAddHabit(self.latest) },
                onBack: { self.latest = OnboardingFlow.back(self.latest) },
                onContinue: { self.latest = OnboardingFlow.next(self.latest) }
            ))
        case OnboardingStep.lockWindow:
            return .lockWindow(LockWindowStep(
                window: s.window,
                onChange: { self.latest = OnboardingFlow.setWindow(s: self.latest, w: $0) },
                onBack: { self.latest = OnboardingFlow.back(self.latest) },
                onContinue: { self.latest = OnboardingFlow.next(self.latest) }
            ))
        case OnboardingStep.shutdown:
            return .shutdown(ShutdownStep(
                night: s.shutdown,
                onFrom: { self.latest = OnboardingFlow.pickShutdownFrom(s: self.latest, minute: $0) },
                onUntil: { self.latest = OnboardingFlow.pickShutdownUntil(s: self.latest, minute: $0) },
                onBack: { self.latest = OnboardingFlow.back(self.latest) },
                onContinue: { self.latest = OnboardingFlow.continueShutdown(self.latest) },
                onSkip: { self.latest = OnboardingFlow.skipShutdown(self.latest) }
            ))
        default:
            return .later(s.step)
        }
    }

    // The step on show, or an issue when another one is.

    func welcome(sourceLocation: SourceLocation = #_sourceLocation) throws -> WelcomeStep {
        guard case .welcome(let step) = shown else { throw wrong("the welcome screen", sourceLocation) }
        return step
    }

    func account(sourceLocation: SourceLocation = #_sourceLocation) throws -> AccountStep {
        guard case .account(let step) = shown else { throw wrong("the sign-in step", sourceLocation) }
        return step
    }

    func habits(sourceLocation: SourceLocation = #_sourceLocation) throws -> HabitsStep {
        guard case .habits(let step) = shown else { throw wrong("the habits step", sourceLocation) }
        return step
    }

    func promise(sourceLocation: SourceLocation = #_sourceLocation) throws -> PromiseDriver {
        guard case .promise(let page) = shown else { throw wrong("the promise", sourceLocation) }
        return page
    }

    func lockWindow(sourceLocation: SourceLocation = #_sourceLocation) throws -> LockWindowStep {
        guard case .lockWindow(let step) = shown else { throw wrong("the lock window step", sourceLocation) }
        return step
    }

    func shutdown(sourceLocation: SourceLocation = #_sourceLocation) throws -> ShutdownStep {
        guard case .shutdown(let step) = shown else { throw wrong("the shutdown step", sourceLocation) }
        return step
    }

    struct NotShown: Error, CustomStringConvertible {
        let description: String
    }

    private func wrong(_ wanted: String, _ sourceLocation: SourceLocation) -> NotShown {
        Issue.record("\(wanted) is not on show at step \(latest.step)", sourceLocation: sourceLocation)
        return NotShown(description: "\(wanted) is not on show at step \(latest.step)")
    }

    // Taps.

    /// A habit row, by its habit's name.
    func row(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> HabitsRow {
        try #require(try habits(sourceLocation: sourceLocation).rows.first { $0.template.title == title }, "no row for \(title)", sourceLocation: sourceLocation)
    }

    /// A tap on a habit row, away from its chip.
    func tapRow(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let step = try habits(sourceLocation: sourceLocation)
        step.onToggle(try row(title, sourceLocation: sourceLocation).template)
    }

    /// What VoiceOver reads on `title`'s chip; nil when the row has none.
    func chip(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> String? {
        let row = try row(title, sourceLocation: sourceLocation)
        return row.chip == nil ? nil : row.chipDescription
    }

    /// A tap on `title`'s chip.
    func tapChip(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let step = try habits(sourceLocation: sourceLocation)
        _ = try #require(try row(title, sourceLocation: sourceLocation).chip, "\(title) has no chip", sourceLocation: sourceLocation)
        step.onCadence(title)
    }

    /// A tap on "Add your own", if the row is there.
    func tapAddOwn(sourceLocation: SourceLocation = #_sourceLocation) throws {
        let step = try habits(sourceLocation: sourceLocation)
        if step.limitLine == nil { step.onAddOwn() }
    }

    /// Opens `title`'s promise, picks `days` (nil for every day) and taps Done.
    func setCadence(_ title: String, _ days: Int?, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try tapChip(title, sourceLocation: sourceLocation)
        let page = try promise(sourceLocation: sourceLocation)
        page.pickDays(days ?? 0)
        page.done()
    }

    /// A tap on the footer's Continue (`onboarding_next`); a button that is off takes none.
    func tapNext(sourceLocation: SourceLocation = #_sourceLocation) {
        switch shown {
        case .account(let step): if step.buttons.contains(.continue) { step.onContinue() }
        case .habits(let step): if step.s.canContinue { step.onContinue() }
        case .lockWindow(let step): step.onContinue()
        case .shutdown(let step): step.onContinue()
        default: Issue.record("no Continue at step \(latest.step)", sourceLocation: sourceLocation)
        }
    }

    /// A tap on the header's back arrow (`page_back`).
    func tapBack(sourceLocation: SourceLocation = #_sourceLocation) {
        switch shown {
        case .account(let step): step.onBack()
        case .habits(let step): step.onBack()
        case .lockWindow(let step): step.onBack()
        case .shutdown(let step): step.onBack()
        default: Issue.record("no back arrow at step \(latest.step)", sourceLocation: sourceLocation)
        }
    }

    /// A tap on Skip (`onboarding_skip`).
    func tapSkip(sourceLocation: SourceLocation = #_sourceLocation) {
        switch shown {
        case .account(let step) where step.buttons.contains(.skip): step.onSkip()
        case .shutdown(let step): step.onSkip()
        default: Issue.record("no Skip at step \(latest.step)", sourceLocation: sourceLocation)
        }
    }

    /// A tap on "Sign in with Google" (`account_sign_in`); it takes none while a sheet is open.
    func tapSignIn(sourceLocation: SourceLocation = #_sourceLocation) throws {
        let step = try account(sourceLocation: sourceLocation)
        guard let button = step.buttons.first(where: { $0.tag == "account_sign_in" }), case .google(_, let enabled) = button else {
            Issue.record("no Google button", sourceLocation: sourceLocation)
            return
        }
        if enabled { step.onSignIn() }
    }

    enum Direction {
        case earlier, later
    }

    /// A tap on − or + of a lock window row; a button that is off takes none.
    func tapStepper(_ row: KeyPath<LockWindowStep, WindowStepper>, _ direction: Direction, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let step = try lockWindow(sourceLocation: sourceLocation)
        let stepper = step[keyPath: row]
        if let to = direction == .earlier ? stepper.earlier : stepper.later { step.onChange(to) }
    }

    /// Moves a shutdown slider to position `index`, as dragging it or VoiceOver's adjust would.
    func slide(_ slider: KeyPath<ShutdownStep, ShutdownSlider>, _ index: Int, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let step = try shutdown(sourceLocation: sourceLocation)
        let moved = step[keyPath: slider]
        (moved.tag == "shutdown_from" ? step.onFrom : step.onUntil)(moved.at(index))
    }
}

/// `text` with every space a no-break space, as the copy writes a time or "4 days a week".
func noBreak(_ text: String) -> String { text.replacingOccurrences(of: " ", with: "\u{00A0}") }

/// `view` drawn as a render test draws a page (the theme with reduce motion on, laid out on the
/// goldens' pixel grid), but at one pixel to the point and without writing a file: for a check
/// that only has to find something in the drawing, at a fraction of a full render's time.
@MainActor
func sketch(_ view: some View, fontScale: Double = 1, width: Double = Shot.width, height: Double = Shot.height) throws -> Pixels {
    let content = KeptTheme(reduceMotion: true) {
        view.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(DaybreakColors.cream)
    }
    .environment(\.keptFontScale, fontScale)
    .environment(\.keptStaticRender, true)
    .environment(\.displayScale, Goldens.density)
    .frame(width: width, height: height)
    .environment(\.colorScheme, .light)
    let renderer = ImageRenderer(content: content)
    renderer.scale = 1
    return Pixels(try #require(renderer.cgImage), scale: 1)
}

/// How big `view` comes out on its own at a font scale, in points: what an Android test reads as
/// a node's size. For a part of `KeptUI` that reports no bounds from inside a page.
@MainActor
func renderedSize(_ view: some View, fontScale: Double = 1, width: Double? = nil) throws -> CGSize {
    let content = KeptTheme(reduceMotion: true) { view }
        .environment(\.keptFontScale, fontScale)
        .environment(\.keptStaticRender, true)
        .environment(\.displayScale, Goldens.density)
        .frame(width: width.map { CGFloat($0) })
        .environment(\.colorScheme, .light)
    let renderer = ImageRenderer(content: content)
    renderer.scale = Goldens.density
    let image = try #require(renderer.cgImage)
    return CGSize(width: Double(image.width) / Goldens.density, height: Double(image.height) / Goldens.density)
}
