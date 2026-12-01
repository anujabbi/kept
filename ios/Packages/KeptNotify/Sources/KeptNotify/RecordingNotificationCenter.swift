// The notification centre for tests and previews. No Kotlin file behind this one: it stands where
// Robolectric's shadow NotificationManager stands in the Android tests.

import Foundation
import KeptCore
import os

/// A notification centre in memory that behaves as the system's does for what KEPT relies on:
/// a request with no time is shown at once, one with a time waits, and a request replaces
/// whatever has its identifier. Nothing is shown while notifications are not allowed.
///
/// A test moves its clock and calls `deliverDue()`, plays the person with `dismiss`, and reads
/// back `pending`, `delivered`, `registered` and the `added` log.
public final class RecordingNotificationCenter: NotificationCenterPort {
    public struct AddFailed: Error, Equatable, Sendable {
        public init() {}
    }

    private struct State {
        var authorization: NotificationAuthorization
        var grantsWhenAsked: Bool
        var pending: [NotificationRequest] = []
        var delivered: [DeliveredNotification] = []
        var categories: Set<NotificationCategory> = []
        var added: [NotificationRequest] = []
        var asked = 0
        var failing = false
    }

    private let state: OSAllocatedUnfairLock<State>
    private let now: @Sendable () -> Instant
    private let zone: @Sendable () -> TimeZone

    /// `now` is the clock: it stamps what is shown at once and decides what `deliverDue()` shows.
    /// `zone` is where a request's wall-clock time is read.
    public init(
        authorization: NotificationAuthorization = .authorized,
        grantsWhenAsked: Bool = true,
        now: @escaping @Sendable () -> Instant = { Instant(epochMilli: 0) },
        zone: @escaping @Sendable () -> TimeZone = { .gmt }
    ) {
        state = OSAllocatedUnfairLock(initialState: State(authorization: authorization, grantsWhenAsked: grantsWhenAsked))
        self.now = now
        self.zone = zone
    }

    // MARK: - What a test sets and reads

    public var authorization: NotificationAuthorization {
        get { state.withLock { $0.authorization } }
        set { state.withLock { $0.authorization = newValue } }
    }

    /// The answer the person gives when asked.
    public var grantsWhenAsked: Bool {
        get { state.withLock { $0.grantsWhenAsked } }
        set { state.withLock { $0.grantsWhenAsked = newValue } }
    }

    /// True makes every `add` throw, as the system's can.
    public var failing: Bool {
        get { state.withLock { $0.failing } }
        set { state.withLock { $0.failing = newValue } }
    }

    /// How many times the system's question was put.
    public var timesAsked: Int { state.withLock { $0.asked } }

    /// Waiting for their time, earliest first.
    public var pending: [NotificationRequest] { state.withLock { $0.pending } }

    /// In Notification Centre, oldest first.
    public var delivered: [DeliveredNotification] { state.withLock { $0.delivered } }

    public var registered: Set<NotificationCategory> { state.withLock { $0.categories } }

    /// Every request handed to `add` that was accepted, in order.
    public var added: [NotificationRequest] { state.withLock { $0.added } }

    /// Shows every waiting request whose time has come on the clock, in the order of their times,
    /// each replacing a shown one with its identifier.
    public func deliverDue() {
        let now = now()
        let zone = zone()
        state.withLock { state in
            let due = state.pending
                .compactMap { request -> (NotificationRequest, Instant)? in
                    guard let at = request.fireAt?.toInstant(zone: zone), !at.isAfter(now) else { return nil }
                    return (request, at)
                }
                .sorted { $0.1 < $1.1 }
            for (request, at) in due {
                state.pending.removeAll { $0.identifier == request.identifier }
                state.delivered.removeAll { $0.request.identifier == request.identifier }
                if state.authorization.allowsPosting {
                    state.delivered.append(DeliveredNotification(request: request, date: at))
                }
            }
        }
    }

    /// The person swipes these away; with no identifiers, everything.
    public func dismiss(_ identifiers: [String]? = nil) {
        state.withLock { state in
            if let identifiers {
                state.delivered.removeAll { identifiers.contains($0.request.identifier) }
            } else {
                state.delivered.removeAll()
            }
        }
    }

    // MARK: - NotificationCenterPort

    public func authorizationStatus() async -> NotificationAuthorization { authorization }

    public func requestAuthorization() async -> Bool {
        state.withLock { state in
            if state.authorization == .notDetermined {
                state.asked += 1
                state.authorization = state.grantsWhenAsked ? .authorized : .denied
            }
            return state.authorization.allowsPosting
        }
    }

    public func add(_ request: NotificationRequest) async throws {
        let now = now()
        try state.withLock { state in
            if state.failing { throw AddFailed() }
            state.added.append(request)
            state.pending.removeAll { $0.identifier == request.identifier }
            if request.fireAt != nil {
                state.pending.append(request)
                state.pending.sort { a, b in
                    guard let first = a.fireAt, let second = b.fireAt else { return false }
                    return first < second
                }
            } else {
                state.delivered.removeAll { $0.request.identifier == request.identifier }
                if state.authorization.allowsPosting {
                    state.delivered.append(DeliveredNotification(request: request, date: now))
                }
            }
        }
    }

    public func pendingRequests() async -> [NotificationRequest] { pending }

    public func removePending(_ identifiers: [String]) async {
        state.withLock { $0.pending.removeAll { identifiers.contains($0.identifier) } }
    }

    public func deliveredNotifications() async -> [DeliveredNotification] { delivered }

    public func removeDelivered(_ identifiers: [String]) async {
        dismiss(identifiers)
    }

    public func categories() async -> Set<NotificationCategory> { registered }

    public func setCategories(_ categories: Set<NotificationCategory>) async {
        state.withLock { $0.categories = categories }
    }
}
