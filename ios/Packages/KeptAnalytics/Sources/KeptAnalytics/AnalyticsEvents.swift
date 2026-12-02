// Every event name, property name and fixed property value KEPT reports (issue #10).
//
// The Android app writes these as string literals at each call site (`analytics.capture(...)` in
// MainActivity.kt, core/data/HabitActions.kt, core/data/RolloverRunner.kt, core/work/Workers.kt,
// core/notify/Reminders.kt, core/lock/ForegroundWatcherService.kt, core/ui/sprig/ShareCard.kt,
// feature/settings/SettingsViewModel.kt, feature/lock/LockViewModel.kt and
// feature/onboarding/OnboardingScreen.kt, and `analytics.register(...)` in
// core/analytics/AnalyticsInitializer.kt). They are collected here so no screen can misspell one,
// and so the names and values in the PostHog project stay the ones Android already sends.
//
// Left out, because they report Android machinery the iPhone app does not have: the events
// `service_restart_attempted` and `lock_off_notification_shown`, their properties `method` and
// `success`, and the super properties `android_sdk` and `manufacturer`.
//
// The privacy rule (see `Analytics`): nothing here names an app, a habit or a goal, and nothing may
// be added that does. `AnalyticsPropertyNamesTests` reads this file and fails on a property name
// that could carry one.

/// The name of every event. Each one lists the properties it is sent with; an event that lists none
/// is sent with none.
public enum AnalyticsEvents {
    /// A habit was ticked. `before_due`, `minutes_after_lock_start`, `source`.
    public static let habitCompleted = "habit_completed"
    /// A tick was taken back.
    public static let habitCompletionUndone = "habit_completion_undone"
    /// Every habit ticked and every must-do session logged, in time. `habit_count`,
    /// `minutes_before_due`.
    public static let dayCompleted = "day_completed"
    /// One per day closed, not per run: a phone that was off for three days reports three.
    /// `kept`, `protected`, `streak`, `form`.
    public static let rollover = "rollover"
    /// Sprig changed form at a rollover. `from`, `to`.
    public static let formEvolved = "form_evolved"
    /// The lock stepped in front of an app. `minutes_to_due`.
    public static let lockShown = "lock_shown"
    /// "Break the lock" opened the break screen.
    public static let lockBreakStarted = "lock_break_started"
    /// "Never mind, go back" on the break screen.
    public static let lockBreakCancelled = "lock_break_cancelled"
    /// The unlock was confirmed. `seconds_waited`.
    public static let lockBroken = "lock_broken"
    /// The lock was off while it should have been holding the phone. `reason`.
    public static let protectionGapRecorded = "protection_gap_recorded"
    /// A reminder was shown. `kind`.
    public static let reminderFired = "reminder_fired"
    /// A button on a reminder was tapped. `kind`, `action`.
    public static let reminderActionTapped = "reminder_action_tapped"
    /// An app was let through the lock. Which app is never reported.
    public static let exceptionAdded = "exception_added"
    /// An exception was taken away. Which app is never reported.
    public static let exceptionRemoved = "exception_removed"
    /// `proof_type`. Never the habit's title.
    public static let habitAdded = "habit_added"
    public static let habitRemoved = "habit_removed"
    /// A change that opens the lock was confirmed while the lock was holding. `setting`.
    public static let settingsChangedDuringLock = "settings_changed_during_lock"
    /// One Grant tap, answered yes. `permission`.
    public static let permissionGranted = "permission_granted"
    /// One Grant tap, answered no. `permission`.
    public static let permissionDenied = "permission_denied"
    /// Sent with the `$screen` view of each onboarding step. `step`.
    public static let onboardingStepViewed = "onboarding_step_viewed"
    /// "Start today". `habit_count`: every ticked row, daily or weekly.
    public static let onboardingCompleted = "onboarding_completed"
    public static let shareCardGenerated = "share_card_generated"
    /// Sent by `GatedAnalytics.setEnabled`, never by a screen.
    public static let analyticsOptIn = "analytics_opt_in"
    /// Sent by `GatedAnalytics.setEnabled`, never by a screen.
    public static let analyticsOptOut = "analytics_opt_out"
}

/// The name of every property, on an event or registered as a super property.
public enum AnalyticsProperties {

    // Super properties: registered once, sent with every event.

    /// `String`. Registered at startup.
    public static let appVersion = "app_version"
    /// `String`. Registered at startup. With `deviceModel`, stands where Android sends
    /// `android_sdk` and `manufacturer`.
    public static let osVersion = "os_version"
    /// `String`, the hardware model. Registered at startup.
    public static let deviceModel = "device_model"
    /// `Int`. As a super property, the number of habits now, registered whenever it changes. Also
    /// a property of `day_completed` and `onboarding_completed`.
    public static let habitCount = "habit_count"
    /// `Int`. As a super property, the streak now, registered whenever it changes. Also a property
    /// of `rollover`.
    public static let streak = "streak"

    // Event properties.

    /// `Bool`, on `habit_completed`.
    public static let beforeDue = "before_due"
    /// `Int`, on `habit_completed`.
    public static let minutesAfterLockStart = "minutes_after_lock_start"
    /// `AnalyticsValues.Source`, on `habit_completed`.
    public static let source = "source"
    /// `Int`, on `day_completed`.
    public static let minutesBeforeDue = "minutes_before_due"
    /// `Bool`, on `rollover`: whether the day counted toward the streak.
    public static let kept = "kept"
    /// `Bool`, on `rollover`.
    public static let protected = "protected"
    /// `AnalyticsValues.Form`, on `rollover`: the form the day ended in.
    public static let form = "form"
    /// `AnalyticsValues.Form`, on `form_evolved`.
    public static let from = "from"
    /// `AnalyticsValues.Form`, on `form_evolved`.
    public static let to = "to"
    /// `Int`, on `lock_shown`.
    public static let minutesToDue = "minutes_to_due"
    /// `Int`, on `lock_broken`: how long the break screen was held open before the unlock was
    /// confirmed.
    public static let secondsWaited = "seconds_waited"
    /// `AnalyticsValues.Reason`, on `protection_gap_recorded`.
    public static let reason = "reason"
    /// `AnalyticsValues.Kind`, on `reminder_fired` and `reminder_action_tapped`.
    public static let kind = "kind"
    /// `AnalyticsValues.Action`, on `reminder_action_tapped`.
    public static let action = "action"
    /// `AnalyticsValues.ProofType`, on `habit_added`.
    public static let proofType = "proof_type"
    /// `AnalyticsValues.Setting`, on `settings_changed_during_lock`.
    public static let setting = "setting"
    /// `AnalyticsValues.Permission`, on `permission_granted` and `permission_denied`.
    public static let permission = "permission"
    /// `Int`, on `onboarding_step_viewed`: numbered as the progress bar shows the steps, from 1.
    public static let step = "step"
    /// `Int`, on the `$screen` view of `Screens.onboarding`: the same number as `step`.
    public static let onboardingStep = "onboarding_step"
}

/// The value of every property that is one of a fixed set of strings.
public enum AnalyticsValues {

    /// `source`: where a tick came from.
    public enum Source {
        public static let app = "app"
        public static let notification = "notification"
    }

    /// `form`, `from`, `to`: a Sprig form.
    public enum Form {
        public static let sprig = "sprig"
        public static let bud = "bud"
        public static let bloom = "bloom"
        public static let thicket = "thicket"
        public static let grove = "grove"
        public static let ancient = "ancient"
        public static let celestial = "celestial"
    }

    /// `reason`: the two gaps Android's `GapRules` can find.
    public enum Reason {
        public static let gapScreenOn = "gap_screen_on"
        public static let gapLockedAppUsed = "gap_locked_app_used"
        /// iPhone only: Screen Time access was switched off while the lock was due. It is the one
        /// gap iOS can have, and Android has no value for it.
        public static let permissionMissing = "permission_missing"
    }

    /// `kind`: the three rungs of the reminder ladder.
    public enum Kind {
        public static let morning = "morning"
        public static let beforeDue = "before_due"
        public static let lastCall = "last_call"
    }

    /// `action`: the button tapped on a reminder.
    public enum Action {
        public static let openApp = "open_app"
        public static let markDone = "mark_done"
    }

    /// `proof_type`.
    public enum ProofType {
        public static let manual = "manual"
        public static let photo = "photo"
    }

    /// `setting`: a change that opens the lock.
    public enum Setting {
        public static let lockWindow = "lock_window"
        public static let habitRemoved = "habit_removed"
        public static let exceptionOn = "exception_on"
        public static let nightLock = "night_lock"
        public static let weeklyGoal = "weekly_goal"
        public static let promiseSwitch = "promise_switch"
    }

    /// `permission`. Android's `usage_access`, `overlay` and `battery` have no counterpart here;
    /// Screen Time stands in for the first two.
    public enum Permission {
        public static let screenTime = "screen_time"
        public static let notifications = "notifications"
        public static let camera = "camera"
    }
}
