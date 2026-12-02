import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// What the lock screen asked for, as the Android tests' `Calls`.
@MainActor
final class LockCalls {
    var completed: [Int] = []
    var undone: [Int] = []
    var photos: [(Int, String)] = []
    var breaks = 0
    var opened = 0
    var weeklyDone: [Int] = []
    var weeklyLogged: [Int] = []
    var weeklyUndone: [Int] = []

    func actions() -> LockActions {
        LockActions(
            onComplete: { self.completed.append($0) },
            onUndo: { self.undone.append($0) },
            onPhoto: { id, path in self.photos.append((id, path)) },
            onBreak: { self.breaks += 1 },
            onOpenApp: { self.opened += 1 },
            onWeeklyDone: { self.weeklyDone.append($0) },
            onWeeklyLog: { self.weeklyLogged.append($0) },
            onWeeklyUndo: { self.weeklyUndone.append($0) }
        )
    }
}

/// What the lock screen says and asks for (issue #127), read from what the view draws
/// (`LockFace`). The taps themselves are in `LockLiveTests`.
@MainActor
struct LockBehaviourTests {
    private func row(_ face: LockFace, _ tag: String) throws -> LockFace.Row { try #require(face.rows.first { $0.tag == tag }, "no row \(tag)") }

    /// On iPhone the screen is inside KEPT and names no app.
    @Test func headlineAndLineNameTheLockedApp() {
        let face = LockFace.of(LockFixtures.state(2, 0))
        #expect(face.headline == "Your apps can wait.")
        #expect(face.headline == IPhoneCopy.lockedHeadline)
        #expect(face.line == "Finish your promised habits to unlock.")
        #expect(face.count == "0 of 2")
    }

    @Test func tapTicksAManualHabitAndHoldUndoesADoneOne() throws {
        let calls = LockCalls()
        let face = LockFace.of(LockFixtures.state(2, 1))
        let second = try row(face, "lock_habit_2")
        #expect(second.state == .toDo && !second.photo)
        second.tick(calls.actions())
        #expect(calls.completed == [2])
        // A done row is drawn as done: `DaybreakHabitRow` takes no tap then, only a hold.
        let first = try row(face, "lock_habit_1")
        #expect(first.state == .done)
        first.undo(calls.actions())
        #expect(calls.undone == [1])
        #expect(calls.completed == [2], "tapping a done row does not tick it again")
    }

    @Test func aPhotoHabitOpensTheCameraAndSavesTheProof() throws {
        // Habit 5 is "Tidy room", a photo habit.
        let calls = LockCalls()
        let face = LockFace.of(LockFixtures.state(6, 0))
        let tidy = try row(face, "lock_habit_5")
        #expect(tidy.photo, "its tap opens the camera, not a plain tick")
        #expect(face.rows.filter(\.photo).map(\.habitId) == [5])
        // The camera saves under proof/ like Home, and hands the path over.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-lock-proof-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = newProofFile(folder).path
        #expect(path.contains("/proof/proof_") && path.hasSuffix(".jpg"), "saved under proof like Home: \(path)")
        tidy.saved(path, calls.actions())
        #expect(calls.completed.isEmpty, "a photo tap is not a plain tick")
        #expect(calls.photos.count == 1)
        #expect(calls.photos.first?.0 == 5)
        #expect(calls.photos.first?.1 == path)
    }

    @Test func aLateTickReadsTooLateNotDone() {
        let face = LockFace.of(LockFixtures.state(3, 2, late: 1))
        #expect(face.rows.map(\.state) == [.doneLate, .done, .toDo])
        // Only the on-time tick reads "Done".
        #expect(face.rows.filter { $0.state == .done }.count == 1)
    }

    /// On iPhone there is no "Phone": "Break the lock" is the footer.
    @Test func phoneOpensTheDialerInOneTapAndBreakGoesToTheBreakFlow() {
        let face = LockFace.of(LockFixtures.state(2, 0))
        #expect(face.footer == .locked("Break the lock"))
        #expect(face.ruled)
        #expect(!face.open)
    }

    @Test func theLastTickOpensTheScreenWithOneButton() {
        let before = LockFace.of(LockFixtures.state(2, 1))
        #expect(before.footer == .locked(LockCopy.break))
        let face = LockFace.of(LockFixtures.state(2, 2))
        #expect(face.headline == "Apps are open.")
        #expect(face.headline == IPhoneCopy.openHeadline)
        #expect(face.line == "Promise kept. Enjoy it.")
        #expect(face.footer == .open("Done"))
        #expect(face.pose == .cheer)
        #expect(face.count == "2 of 2")
    }

    /// With ten habits the list is cut off at the footer: the sky above it and the footer under
    /// it are drawn exactly as with two.
    @Test func onlyTheListScrollsWithTenHabits() throws {
        try Shot.page("lock_scroll_10") { LockScreen(state: LockFixtures.state(10, 0), actions: LockActions()) }
        try Shot.page("lock_scroll_2") { LockScreen(state: LockFixtures.state(2, 0), actions: LockActions()) }
        let ten = try #require(GoldenPixels(try LockShots.image("lock_scroll_10")))
        let two = try #require(GoldenPixels(try LockShots.image("lock_scroll_2")))
        #expect(LockShots.share(ten, two, rows: 0..<280) == 0, "the headline stays put")
        let footer = try lockFooterHeight(LockFixtures.state(10, 0), width: Shot.width, fontScale: 1)
        // From just under the footer's rule, where the last row of the list is cut off.
        #expect(LockShots.share(ten, two, rows: (Shot.height - footer + 2)..<Shot.height) == 0, "the footer stays put")
        // And the list does reach the footer: the row cut off there is not ground colour all the way.
        #expect(LockShots.share(ten, two, rows: 500..<(Shot.height - footer - 2)) > 0.01)
        #expect(LockFace.of(LockFixtures.state(10, 0)).rows.count == 10)
    }
}

#if canImport(AppKit)
/// The lock screen in a window, where a click lands: that each control asks for the right thing.
@MainActor
@Suite(.serialized, .enabled(if: lockHasScreenSession()))
struct LockLiveTests {
    // At 412 × 915 and font 1.0 the rows start 320 down and are 56 tall, 8 apart; the footer's
    // button row is 56 tall, 28 above the bottom, and "Break the lock" is its right half.
    private func rowY(_ index: Int) -> Double { 320 + 28 + Double(index) * 64 }
    private let footerY = 915.0 - 28 - 28

    @Test func tapTicksAManualHabitAndHoldUndoesADoneOne() async throws {
        let calls = LockCalls()
        let stage = LockStage(LockScreen(state: LockFixtures.state(2, 1), actions: calls.actions()))
        defer { stage.close() }
        try await stage.settle()
        try await stage.click(x: 206, y: rowY(1), until: "the tick") { !calls.completed.isEmpty }
        #expect(Set(calls.completed) == [2])
        try await stage.click(x: 206, y: rowY(0), hold: 0.9, until: "the undo") { !calls.undone.isEmpty }
        #expect(Set(calls.undone) == [1])
        #expect(Set(calls.completed) == [2], "a done row is never ticked again")
    }

    @Test func breakGoesToTheBreakFlowAndDoneCloses() async throws {
        let calls = LockCalls()
        let locked = LockStage(LockScreen(state: LockFixtures.state(2, 0), actions: calls.actions()))
        try await locked.settle()
        try await locked.click(x: 300, y: footerY, until: "Break the lock") { calls.breaks > 0 }
        let breaks = calls.breaks
        // The left half of the row, where Android has "Phone", does nothing.
        try locked.click(x: 110, y: footerY)
        try await locked.settle()
        #expect(calls.breaks == breaks && calls.opened == 0)
        #expect(calls.completed.isEmpty)
        locked.close()

        let open = LockStage(LockScreen(state: LockFixtures.state(2, 2), actions: calls.actions()))
        defer { open.close() }
        try await open.settle()
        try await open.click(x: 206, y: footerY, until: "Done") { calls.opened > 0 }
        #expect(calls.breaks == breaks)
    }

    @Test func theWeeklyButtonAndTheTodayRowBothMarkThisGoalDone() async throws {
        let calls = LockCalls()
        let stage = LockStage(LockScreen(state: WeeklyLockFixtures.nothingDone(), actions: calls.actions()))
        defer { stage.close() }
        try await stage.settle()
        // The gold button sits right over the footer's 96; today's row is 472 down.
        try await stage.click(x: 206, y: 915 - 96 - 28, until: "the gold button") { !calls.weeklyDone.isEmpty }
        let afterButton = calls.weeklyDone.count
        try await stage.click(x: 206, y: 472, until: "today's row") { calls.weeklyDone.count > afterButton }
        #expect(Set(calls.weeklyDone) == [1])
        try await stage.click(x: 300, y: footerY, until: "Break the lock") { calls.breaks > 0 }
    }

    @Test func aWeeklyRowInTheHabitsListLogsAndUndoesItsSession() async throws {
        let calls = LockCalls()
        // "Exercise" done, "Read" to do, then the session's row.
        let stage = LockStage(LockScreen(state: WeeklyLockFixtures.combined(), actions: calls.actions()))
        try await stage.settle()
        try await stage.click(x: 206, y: rowY(2), until: "the session's row") { !calls.weeklyLogged.isEmpty }
        #expect(Set(calls.weeklyLogged) == [1])
        stage.close()

        let logged = WeeklyLockFixtures.state(2, 1, WeeklyLockFixtures.goal(1, "Exercise", 4, WeeklyLockFixtures.wednesday, 3))
        let done = LockStage(LockScreen(state: logged, actions: calls.actions()))
        defer { done.close() }
        try await done.settle()
        try await done.click(x: 206, y: rowY(2), hold: 0.9, until: "the undo") { !calls.weeklyUndone.isEmpty }
        #expect(Set(calls.weeklyUndone) == [1])
    }
}
#endif
