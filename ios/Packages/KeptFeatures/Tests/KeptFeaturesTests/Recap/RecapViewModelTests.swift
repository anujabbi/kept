// Not a port: the recap's view model over an in-memory store, and a frame of the kept-day moment
// to look at. The Android tests cover the view model only through `RecapBehaviourTest`.

import Foundation
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

@MainActor
struct RecapViewModelTests {
    private func deps() throws -> Dependencies {
        try Dependencies.inMemory(time: TestClock(LocalDate(2026, 11, 21).atTime(12, 0).toInstant(zone: .gmt)).time)
    }

    private func day(_ date: String, streakEnd: Int, counted: Bool = false, done: Int = 2) -> DayRecordEntity {
        DayRecordEntity(date: date, habitsDone: done, habitsTotal: 2, countedForStreak: counted, streakEnd: streakEnd, finalized: true)
    }

    /// Runs the view model until `done` holds for its state, then stops it.
    private func state(_ vm: RecapViewModel, until done: @escaping (RecapUi) -> Bool) async throws -> RecapUi {
        let running = Task { await vm.run() }
        defer { running.cancel() }
        for _ in 0..<500 where !done(vm.state) { try await Task.sleep(for: .milliseconds(10)) }
        return vm.state
    }

    @Test func startsOnTheDayWithNothingRecorded() throws {
        let vm = RecapViewModel(deps: try deps(), date: "2026-11-20")
        #expect(vm.state == RecapUi(record: nil, date: LocalDate(2026, 11, 20), streakReset: false))
        #expect(RecapContent(s: vm.state, onClose: {}).words.headline == "Nothing recorded.")
    }

    @Test func showsTheDaysRecord() async throws {
        let deps = try deps()
        try await deps.graph.database.dayRecordDao().upsert(day("2026-11-19", streakEnd: 11, counted: true))
        try await deps.graph.database.dayRecordDao().upsert(day("2026-11-20", streakEnd: 12, counted: true))
        let vm = RecapViewModel(deps: deps, date: "2026-11-20")
        let state = try await state(vm) { $0.record != nil }
        #expect(state.record == day("2026-11-20", streakEnd: 12, counted: true))
        #expect(state.date == LocalDate(2026, 11, 20))
        #expect(state.outcome == .kept)
        #expect(!state.streakReset)
    }

    /// The day that took a live streak to 0 says so (issue #16); the day before decides it.
    @Test func aDayThatResetTheStreakIsDerivedFromTheDayBefore() async throws {
        let deps = try deps()
        try await deps.graph.database.dayRecordDao().upsert(day("2026-11-19", streakEnd: 5, counted: true))
        try await deps.graph.database.dayRecordDao().upsert(day("2026-11-20", streakEnd: 0, done: 1))
        let vm = RecapViewModel(deps: deps, date: "2026-11-20")
        let state = try await state(vm) { $0.streakReset }
        #expect(state.outcome == .slipped)
        #expect(state.streakReset)
        #expect(RecapContent(s: state, onClose: {}).words.line == "Streak reset. Tomorrow is fresh.")
    }

    @Test func aChangeToTheRecordReachesTheState() async throws {
        let deps = try deps()
        let vm = RecapViewModel(deps: deps, date: "2026-11-20")
        let running = Task { await vm.run() }
        defer { running.cancel() }
        try await deps.graph.database.dayRecordDao().upsert(day("2026-11-20", streakEnd: 3, counted: true))
        for _ in 0..<500 where vm.state.record == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(vm.state.record?.streakEnd == 3)
    }

    /// A key that is not a date opens the page with nothing recorded rather than stopping the app.
    @Test func aKeyThatIsNotADateShowsNothingRecorded() async throws {
        let vm = RecapViewModel(deps: try deps(), date: "yesterday")
        await vm.run()
        #expect(vm.state.record == nil)
        #expect(vm.state.date == LocalDate(2026, 11, 21))
    }

    /// The page inside the reference phone's bars (a 52pt status bar, a 24pt gesture bar), laid
    /// over the capture of the same day: kept at 14, the day Sprig became Thicket. The phone's own
    /// status bar and gesture pill, and Sprig caught mid-cheer, are what is left.
    @Test func onTheReferencePhone() throws {
        let capture = try #require(Goldens.shot("recap_kept"), "missing docs/ios/phase0/shots/recap_kept.png")
        let ui = RecapUi(
            record: DayRecordEntity(
                date: "2026-11-30", habitsDone: 2, habitsTotal: 2, countedForStreak: true, formId: SprigForm.thicket.id, streakEnd: 14, finalized: true
            ),
            date: LocalDate(2026, 11, 30)
        )
        let recorder = RecapMetricsRecorder()
        try Shot.page("recap_on_phone", width: Double(capture.width) / Goldens.density, height: Double(capture.height) / Goldens.density) {
            RecapContent(s: ui, onClose: {})
                .environment(\.windowInsets, WindowInsets(statusBars: 52, navigationBars: 24))
                .environment(\.recapMetrics, recorder)
        }
        let metrics = try #require(recorder.last)
        #expect(metrics.crest == 52 + 352)
        #expect(metrics.scrollRange <= 0.5)
        guard let mine = PageGolden.load(Render.directory.appendingPathComponent("recap_on_phone.png")), let ours = GoldenPixels(mine),
              let theirs = GoldenPixels(capture), let difference = ours.difference(from: theirs) else {
            Issue.record("the render is not the capture's size")
            return
        }
        if let map = difference.map.image { PageGolden.write(map, Render.directory.appendingPathComponent("recap_on_phone_diff.png")) }
        print("phone recap_kept: \(String(format: "%.3f", difference.share * 100))% of pixels apart")
        #expect(difference.share < 0.04)
    }

    /// The kept-day moment 1.5s in, for a person to look at: petals in the air, the bar part grown.
    @Test func aFrameOfTheMoment() throws {
        let screen = try PageGolden.size("recap_kept_font1.0")
        let view = KeptTheme(reduceMotion: false) {
            RecapContent(s: RecapFixtures.kept, onClose: {}, playIntro: true, clock: .frozen(ms: 1_500))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(DaybreakColors.cream)
        }
        .environment(\.keptStaticRender, true)
        .environment(\.displayScale, Shot.scale)
        let image = try Render.png(view, width: screen.width, height: screen.height, scale: Shot.scale, name: "recap_kept_moment_1500ms").image
        #expect(image.width > 0)
    }
}
