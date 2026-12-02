// Port of core/data/DayCompletion.kt.

/// Whether a KEPT screen is in front of the user right now (issue #9).
///
/// A protocol so the data layer can ask without depending on UIKit: the celebration is a
/// full-screen moment, and when nothing of KEPT is on screen there is nothing to show it on.
public protocol ForegroundSignal: Sendable {
    var isForeground: Bool { get }
}

/// What happens outside the data layer when the day is finished on time (issue #9).
///
/// `HabitActions` records the day and raises this; the notification layer decides what
/// Notification Centre should look like afterwards. Keeping it a protocol is what lets
/// `HabitActions` stay a plain use-case type: building one asks for no notification permission,
/// and the data layer keeps no dependency on the notification package.
public protocol DayCompletionReactor: Sendable {
    func onDayCompleted() async throws

    /// The last habit was ticked in time but a weekly goal's must-do session still keeps the day
    /// open (story #176). Nothing is finished yet, so `onDayCompleted` is not raised; a reminder
    /// about habits that are now all done still has to come down.
    func onHabitsDoneDayOpen() async throws
}

extension DayCompletionReactor {
    public func onHabitsDoneDayOpen() async throws {}
}
