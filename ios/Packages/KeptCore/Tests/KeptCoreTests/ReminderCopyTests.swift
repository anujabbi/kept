import Testing
@testable import KeptCore

/// Port of `ReminderCopyTest.kt`. Reminder wording (issue #9). The middle step used to say a
/// hardcoded "2 hours left" whatever the window was; every duration in the copy is now phrased from
/// the step's real delta.
struct ReminderCopyTests {
    @Test func durationsReadShort() {
        #expect(ReminderCopy.duration(1) == "1 minute")
        #expect(ReminderCopy.duration(30) == "30 minutes")
        #expect(ReminderCopy.duration(60) == "1 hour")
        #expect(ReminderCopy.duration(120) == "2 hours")
        #expect(ReminderCopy.duration(105) == "1h 45m")
        #expect(ReminderCopy.duration(14 * 60) == "14 hours")
    }

    @Test func theMorningStepCountsTheThingsLeft() {
        #expect(ReminderCopy.title(kind: .morning, remaining: 2, minutesBeforeDue: 840, streakDays: 4) == "2 things today")
        #expect(ReminderCopy.title(kind: .morning, remaining: 1, minutesBeforeDue: 840, streakDays: 0) == "1 thing today")
    }

    @Test func theLaterStepsSayTheRealTimeLeft() {
        #expect(
            ReminderCopy.title(kind: .beforeDue, remaining: 2, minutesBeforeDue: 120, streakDays: 4)
                == "2 hours left. 4-day streak on the line."
        )
        #expect(
            ReminderCopy.title(kind: .lastCall, remaining: 1, minutesBeforeDue: 30, streakDays: 0)
                == "30 minutes left. Sprig is waiting."
        )
    }

    @Test func aShortWindowSaysWhatIsReallyLeftNotTwoHours() {
        #expect(
            ReminderCopy.title(kind: .beforeDue, remaining: 1, minutesBeforeDue: 30, streakDays: 0)
                == "30 minutes left. Sprig is waiting."
        )
    }

    @Test func bodiesMatchTheStep() {
        #expect(
            ReminderCopy.body(kind: .morning, remaining: 2, dueMinute: 21 * 60)
                == "Apps lock until they're done. You have until 9:00 pm."
        )
        #expect(
            ReminderCopy.body(kind: .beforeDue, remaining: 2, dueMinute: 21 * 60)
                == "2 habits to go. Apps stay locked until then."
        )
        #expect(
            ReminderCopy.body(kind: .lastCall, remaining: 1, dueMinute: 21 * 60)
                == "1 habit to go. Apps stay locked until then."
        )
    }
}
