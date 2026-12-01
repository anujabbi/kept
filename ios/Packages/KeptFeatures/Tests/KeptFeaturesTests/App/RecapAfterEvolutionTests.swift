import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures

/// Port of `RecapAfterEvolutionTest`. The recap after "Sprig is now …" closes (issue #188): a
/// rollover has left an unseen unlock and a pending recap, Home opens the evolution screen, and
/// "Carry on" leads to the recap.
///
/// What it guards: Home keeps the last state it saw while another page covers it, and it leaves
/// for the recap before it reads a newer one. If that remembered value alone decides whether a
/// recap is pending, every return to Home opens the recap again, and Done and Back seem to do
/// nothing.
///
/// Android drives its real screens in a navigation graph. This is the same walk on what decides
/// it here: the real `HomeViewModel` and `RevealViewModel` on an in-memory store, and an
/// `AppNavigator` wired as `KeptApp` wires Home, the evolution screen and the recap. `ShownHome`
/// stands in for `HomeScreen`: it runs the view model while Home is in front and does what the
/// screen's two effects do with the state Home holds.
@MainActor
struct RecapAfterEvolutionTests {
    // Thursday 26 November 2026, just after the rollover that closed the 25th.
    private let today = LocalDate.of(2026, 11, 26)
    private let yesterday = "2026-11-25"

    /// Home under the navigator, as `KeptApp` shows it.
    @MainActor
    private final class ShownHome {
        let vm: HomeViewModel
        private let nav: AppNavigator
        private var following: Task<Void, Never>?

        init(_ deps: Dependencies, _ nav: AppNavigator) {
            vm = HomeViewModel(deps: deps)
            self.nav = nav
        }

        var state: HomeUiState { vm.state }

        /// Home is in front and follows the store: the screen's `.task`.
        func resume() {
            guard following == nil else { return }
            following = Task { [vm] in await vm.run() }
        }

        /// Home is covered and stops following the store. Its state keeps the last value it saw.
        func stop() {
            following?.cancel()
            following = nil
        }

        /// What `HomeScreen` does with the state Home holds: surface a fresh evolution first,
        /// then, with Home in front, a pending recap. `KeptApp` opens both from Home only.
        func effects() {
            let s = vm.state
            if let id = s.unseenUnlock?.id {
                nav.navigateFrom(from: .home, to: .reveal(galleryId: id))
            }
            if nav.current == .home && s.pendingRecapDate != nil && s.unseenUnlock == nil {
                vm.openPendingRecap { [nav] date in nav.navigateFrom(from: .home, to: .recap(date: date)) }
            }
        }
    }

    /// The app on the three destinations the test walks.
    @MainActor
    private struct App {
        let store: TestStore
        let nav: AppNavigator
        let home: ShownHome

        func pendingRecap() async throws -> String? { try await store.settings().pendingRecapDate }

        /// Time passes with the app left alone. Past five seconds Home's state has stopped
        /// following the store: on Android it is shared `WhileSubscribed(5_000)`.
        func leaveFor(_ seconds: Int) {
            if seconds > 5 { home.stop() }
            store.clock.advance(byMillis: Millis.ofSeconds(seconds))
        }
    }

    /// What a rollover that evolves Sprig leaves behind: the closed day, an unseen unlock, a pending recap.
    private func rolloverWithEvolution(_ store: TestStore) async throws -> Int {
        let deps = store.deps
        _ = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        try await deps.graph.database.dayRecordDao().upsert(
            DayRecordEntity(
                date: yesterday, habitsDone: 1, habitsTotal: 1, countedForStreak: true,
                levelEnd: 15, formId: SprigForm.thicket.id, streakEnd: 14, finalized: true
            )
        )
        try await deps.sprig.insertUnlock(form: .thicket, date: try #require(LocalDate.parse(yesterday)), streak: 14)
        try await deps.prefs.updateSettings { [yesterday] settings in
            var rolled = settings
            rolled.onboardingDone = true
            rolled.pendingRecapDate = yesterday
            return rolled
        }
        var unseen: [GalleryCard] = []
        for await cards in deps.sprig.unseenUnlocks() {
            unseen = cards
            break
        }
        try #require(unseen.count == 1)
        return unseen[0].id
    }

    /// Evolution screen up for `onEvolution` seconds, then "Carry on": the recap is on top of Home.
    private func carryOnToTheRecap(onEvolution: Int) async throws -> App {
        let store = try TestStore(today, hour: 0, minute: 5)
        let unlock = try await rolloverWithEvolution(store)
        let nav = AppNavigator()
        let app = App(store: store, nav: nav, home: ShownHome(store.deps, nav))
        let home = app.home
        home.resume()
        try await eventually("Home shows the unlock") { home.state.loaded && home.state.unseenUnlock?.id == unlock }
        home.effects()
        #expect(nav.stack == [.home, .reveal])
        #expect(nav.todayPath == [.reveal(galleryId: unlock)])

        // The unlock is marked seen as the evolution screen opens, and Home's state hears of it
        // while it is still following the store: a pending recap, nothing unseen.
        let reveal = RevealViewModel(deps: store.deps, galleryId: unlock)
        reveal.seen()
        try await eventually("Home hears the unlock was seen") { home.state.unseenUnlock == nil && home.state.pendingRecapDate == yesterday }
        app.leaveFor(onEvolution)
        nav.popFrom(.reveal)  // "Carry on"
        #expect(nav.stack == [.home])
        home.effects()
        try await eventually("the recap opens") { nav.stack == [.home, .recap] }
        #expect(nav.todayPath == [.recap(date: yesterday)])
        try await eventually("the recap is taken") { try await app.pendingRecap() == nil }
        return app
    }

    /// The recap is gone and nothing opens over Home again, at once or once Home follows the store.
    private func assertHomeStays(_ app: App) async throws {
        let (nav, home) = (app.nav, app.home)
        #expect(nav.stack == [.home])
        // Home is back with whatever it remembered, and its effects run on that.
        home.effects()
        home.resume()
        // Home follows the store again and hears that nothing is pending.
        try await eventually("Home hears nothing is pending") { home.state.pendingRecapDate == nil }
        home.effects()
        app.leaveFor(6)
        // Long enough for a recap opened on the remembered date to have shown up.
        try await Task.sleep(for: .milliseconds(200))
        #expect(nav.stack == [.home], "the recap must not come back")
        #expect(!nav.todayPath.contains { $0.pattern == .recap })
        #expect(try await app.pendingRecap() == nil)
    }

    @Test func doneClosesTheRecapAfterTenSecondsOnTheEvolutionScreen() async throws {
        let app = try await carryOnToTheRecap(onEvolution: 10)
        defer { app.home.stop() }
        // Home stopped following before it left for the recap, so it still remembers the date.
        #expect(app.home.state.pendingRecapDate == yesterday)
        app.nav.popFrom(.recap)  // "Done", as `KeptApp` wires the recap's `onClose`
        try await assertHomeStays(app)
    }

    @Test func backClosesTheRecapAfterTenSecondsOnTheEvolutionScreen() async throws {
        let app = try await carryOnToTheRecap(onEvolution: 10)
        defer { app.home.stop() }
        #expect(app.home.state.pendingRecapDate == yesterday)
        app.nav.popBackStack()  // the system's Back
        try await assertHomeStays(app)
    }

    @Test func doneClosesTheRecapWhenCarryOnIsTappedAtOnce() async throws {
        let app = try await carryOnToTheRecap(onEvolution: 0)
        defer { app.home.stop() }
        app.nav.popFrom(.recap)
        try await assertHomeStays(app)
    }

    #if canImport(AppKit)
    /// Not in the Android file, which is this walk three times over: the same walk once through
    /// the real shell, `KeptApp` with its real screens in a window on this Mac, so the wiring
    /// `ShownHome` stands in for above is itself under test. Home goes on following the store
    /// under the evolution screen, and hears there that the unlock was seen; the recap must wait
    /// until Home is in front to be taken, or it is taken with nowhere to open and never shown.
    @Test func theRecapWaitsForHomeAndOpensOnceInTheRealShell() async throws {
        guard hasScreenSession() else {
            print("RecapAfterEvolutionTests: no screen session here, so the real shell is not walked")
            return
        }
        let store = try TestStore(today, hour: 0, minute: 5)
        let unlock = try await rolloverWithEvolution(store)
        // The rollover that left all this has run: resuming the app must find nothing more to close.
        try await store.deps.prefs.updateSprig { [yesterday] sprig in
            var rolled = sprig
            rolled.lastRolloverDate = LocalDate.parse(yesterday)
            return rolled
        }
        let nav = AppNavigator()
        let stage = LiveStage { KeptApp(deps: store.deps, navigator: nav) }
        defer { stage.close() }
        func pendingRecap() async throws -> String? { try await store.settings().pendingRecapDate }
        /// Lets the window's views run until `condition` holds.
        func shown(_ what: String, _ condition: () async throws -> Bool) async throws {
            try await eventually(what) {
                await stage.settle()
                return try await condition()
            }
        }

        try await shown("the evolution screen opens") { nav.todayPath == [.reveal(galleryId: unlock)] }
        // The unlock is marked seen as the evolution screen opens, and Home hears of it.
        try await shown("the unlock is seen") {
            for await cards in store.deps.sprig.unseenUnlocks() { return cards.isEmpty }
            return false
        }
        for _ in 0..<10 { await stage.settle() }
        #expect(nav.stack == [.home, .reveal])
        #expect(try await pendingRecap() == yesterday, "the recap was taken while the evolution screen covered Home")

        nav.popFrom(.reveal)  // "Carry on"
        try await shown("the recap opens") { nav.todayPath == [.recap(date: yesterday)] }
        try await shown("the recap is taken") { try await pendingRecap() == nil }

        nav.popFrom(.recap)  // "Done"
        for _ in 0..<10 { await stage.settle() }
        #expect(nav.stack == [.home], "the recap must not come back")
        #expect(try await pendingRecap() == nil)
    }
    #endif
}
