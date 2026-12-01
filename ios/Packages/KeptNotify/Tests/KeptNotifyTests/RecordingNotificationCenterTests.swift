// The fake has to behave as the system does for the tests that lean on it to mean anything.

import Foundation
import KeptCore
import KeptData
import Testing
@testable import KeptNotify

struct RecordingNotificationCenterTests {
    private func request(_ id: String, _ title: String = "t", at: LocalDateTime? = nil) -> NotificationRequest {
        NotificationRequest(identifier: id, title: title, body: "b", fireAt: at)
    }

    @Test func aRequestWithNoTimeIsShownAtOnceAndReplacesItsOwnKind() async throws {
        let center = RecordingNotificationCenter(now: { at("2026-11-25", "09:00") })
        try await center.add(request("a", "first"))
        try await center.add(request("b"))
        try await center.add(request("a", "second"))
        #expect(await center.deliveredNotifications().map(\.request.title) == ["t", "second"])
        #expect(center.delivered.allSatisfy { $0.date == at("2026-11-25", "09:00") })
        #expect(center.pending.isEmpty)
        #expect(center.added.count == 3)

        await center.removeDelivered(["b", "missing"])
        #expect(center.delivered.map(\.request.identifier) == ["a"])
    }

    @Test func aRequestWithATimeWaitsForIt() async throws {
        let clock = TestClock(at("2026-11-25", "06:00"))
        let center = RecordingNotificationCenter(now: { clock.now }, zone: { .gmt })
        try await center.add(request("late", at: wall("2026-11-25", "20:30")))
        try await center.add(request("early", "old", at: wall("2026-11-25", "07:00")))
        try await center.add(request("early", "new", at: wall("2026-11-25", "07:00")))
        #expect(await center.pendingRequests().map(\.title) == ["new", "t"])
        #expect(center.delivered.isEmpty)

        clock.now = at("2026-11-25", "06:59")
        center.deliverDue()
        #expect(center.delivered.isEmpty)

        clock.now = at("2026-11-25", "07:00")
        center.deliverDue()
        #expect(center.delivered.map(\.request.title) == ["new"])
        #expect(center.delivered.first?.date == at("2026-11-25", "07:00"))
        #expect(center.pending.map(\.identifier) == ["late"])

        // Scheduled again under an identifier that is showing: the one showing stays until the
        // new one's time, then gives way.
        try await center.add(request("early", "tomorrow", at: wall("2026-11-26", "07:00")))
        #expect(center.delivered.map(\.request.title) == ["new"])
        await center.removePending(["late"])
        clock.now = at("2026-11-26", "08:00")
        center.deliverDue()
        #expect(center.delivered.map(\.request.title) == ["tomorrow"])
        #expect(center.pending.isEmpty)
    }

    @Test func nothingIsShownWhileNotAllowedAndAnAddCanFail() async throws {
        let center = RecordingNotificationCenter(authorization: .denied)
        try await center.add(request("a"))
        #expect(center.delivered.isEmpty)
        center.failing = true
        await #expect(throws: RecordingNotificationCenter.AddFailed.self) { try await center.add(request("b")) }
        #expect(center.added.map(\.identifier) == ["a"])
    }

    @Test func categoriesAreReplacedAsAWhole() async {
        let center = RecordingNotificationCenter()
        let one = NotificationCategory(identifier: "one", actions: [NotificationAction(identifier: "x", title: "X")])
        let two = NotificationCategory(identifier: "two", actions: [])
        await center.setCategories([one, two])
        await center.setCategories([two])
        #expect(await center.categories() == [two])
    }

    @Test func theLedgerInDefaultsKeepsWhatItIsGiven() throws {
        let suite = "kept.notify.tests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let ledger = DefaultsReminderLedger(suiteName: suite)
        #expect(ledger.load().isEmpty)
        let rungs = [ScheduledRung(kind: "morning", at: 1_795_590_000_000), ScheduledRung(kind: "before_due", at: 1_795_633_200_000)]
        ledger.save(rungs)
        // Another object over the same suite, as another launch would build.
        #expect(DefaultsReminderLedger(suiteName: suite).load() == rungs)
        // An entry that cannot be read is left out.
        try #require(UserDefaults(suiteName: suite)).set(["morning=12", "nonsense", "last_call=x"], forKey: DefaultsReminderLedger.key)
        #expect(ledger.load() == [ScheduledRung(kind: "morning", at: 12)])
        ledger.save([])
        #expect(ledger.load().isEmpty)
    }
}
