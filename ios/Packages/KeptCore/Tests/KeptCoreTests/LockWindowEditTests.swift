import Testing
@testable import KeptCore

/// Port of `LockWindowEditTest.kt`. What Set in the two lock window editors saves, and what it asks
/// during a lock (issue #154).
struct LockWindowEditTests {
    private let from = 7 * 60
    private let due = 21 * 60

    @Test func lockAppsFromAsksAboutWhenTheLockStarts() throws {
        let edit = try #require(LockWindowEdit.of(field: .lockFrom, picked: 6 * 60 + 30, from: from, due: due))
        #expect(edit.confirm == "Your apps are locked right now. Changing when the lock starts opens them early. Still change it?")
        #expect(edit.confirm == SettingsCopy.lockFromWhileLocked)
        #expect(edit.from == 6 * 60 + 30)
        #expect(edit.due == due)
    }

    @Test func giveUpTimeKeepsItsCopy() throws {
        let edit = try #require(LockWindowEdit.of(field: .giveUp, picked: 22 * 60, from: from, due: due))
        #expect(edit.confirm == "Your apps are locked right now. Changing the give-up time opens them early. Still change it?")
        #expect(edit.confirm == SettingsCopy.giveUpWhileLocked)
        #expect(edit.from == from)
        #expect(edit.due == 22 * 60)
    }

    @Test func setWithAnUnchangedTimeIsNoChange() {
        #expect(LockWindowEdit.of(field: .lockFrom, picked: from, from: from, due: due) == nil)
        #expect(LockWindowEdit.of(field: .giveUp, picked: due, from: from, due: due) == nil)
    }

    @Test func theOtherFieldMatchingDoesNotCountAsUnchanged() throws {
        // Picking the give-up time's value in "Lock apps from" is still a change to the start.
        let edit = try #require(LockWindowEdit.of(field: .lockFrom, picked: due, from: from, due: due))
        #expect(edit.from == due)
    }
}
