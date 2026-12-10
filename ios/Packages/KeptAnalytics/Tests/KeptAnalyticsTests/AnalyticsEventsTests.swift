import KeptAnalytics
import Testing

/// The names in `AnalyticsEvents.swift` and `Screens.swift`, pinned to what the Android app sends
/// (docs/ios/INVENTORY-LOGIC.md, section 6). Both apps report to one PostHog project, so a
/// constant that drifts from its Android spelling splits an event in two.
struct AnalyticsEventsTests {

    @Test func everyEventKeepsItsAndroidName() {
        #expect(AnalyticsEvents.habitCompleted == "habit_completed")
        #expect(AnalyticsEvents.habitCompletionUndone == "habit_completion_undone")
        #expect(AnalyticsEvents.dayCompleted == "day_completed")
        #expect(AnalyticsEvents.rollover == "rollover")
        #expect(AnalyticsEvents.formEvolved == "form_evolved")
        #expect(AnalyticsEvents.lockShown == "lock_shown")
        #expect(AnalyticsEvents.lockBreakStarted == "lock_break_started")
        #expect(AnalyticsEvents.lockBreakCancelled == "lock_break_cancelled")
        #expect(AnalyticsEvents.lockBroken == "lock_broken")
        #expect(AnalyticsEvents.protectionGapRecorded == "protection_gap_recorded")
        #expect(AnalyticsEvents.reminderFired == "reminder_fired")
        #expect(AnalyticsEvents.reminderActionTapped == "reminder_action_tapped")
        #expect(AnalyticsEvents.exceptionAdded == "exception_added")
        #expect(AnalyticsEvents.exceptionRemoved == "exception_removed")
        #expect(AnalyticsEvents.habitAdded == "habit_added")
        #expect(AnalyticsEvents.habitRemoved == "habit_removed")
        #expect(AnalyticsEvents.settingsChangedDuringLock == "settings_changed_during_lock")
        #expect(AnalyticsEvents.permissionGranted == "permission_granted")
        #expect(AnalyticsEvents.permissionDenied == "permission_denied")
        #expect(AnalyticsEvents.onboardingStepViewed == "onboarding_step_viewed")
        #expect(AnalyticsEvents.onboardingCompleted == "onboarding_completed")
        #expect(AnalyticsEvents.shareCardGenerated == "share_card_generated")
        #expect(AnalyticsEvents.analyticsOptIn == "analytics_opt_in")
        #expect(AnalyticsEvents.analyticsOptOut == "analytics_opt_out")
        #expect(GatedAnalytics.eventOptIn == "analytics_opt_in")
        #expect(GatedAnalytics.eventOptOut == "analytics_opt_out")
    }

    @Test func everyPropertyKeepsItsAndroidName() {
        #expect(AnalyticsProperties.beforeDue == "before_due")
        #expect(AnalyticsProperties.minutesAfterLockStart == "minutes_after_lock_start")
        #expect(AnalyticsProperties.source == "source")
        #expect(AnalyticsProperties.habitCount == "habit_count")
        #expect(AnalyticsProperties.minutesBeforeDue == "minutes_before_due")
        #expect(AnalyticsProperties.kept == "kept")
        #expect(AnalyticsProperties.protected == "protected")
        #expect(AnalyticsProperties.streak == "streak")
        #expect(AnalyticsProperties.form == "form")
        #expect(AnalyticsProperties.from == "from")
        #expect(AnalyticsProperties.to == "to")
        #expect(AnalyticsProperties.minutesToDue == "minutes_to_due")
        #expect(AnalyticsProperties.secondsWaited == "seconds_waited")
        #expect(AnalyticsProperties.reason == "reason")
        #expect(AnalyticsProperties.kind == "kind")
        #expect(AnalyticsProperties.action == "action")
        #expect(AnalyticsProperties.proofType == "proof_type")
        #expect(AnalyticsProperties.setting == "setting")
        #expect(AnalyticsProperties.permission == "permission")
        #expect(AnalyticsProperties.step == "step")
        #expect(AnalyticsProperties.onboardingStep == "onboarding_step")
        #expect(AnalyticsProperties.appVersion == "app_version")
    }

    /// `os_version` and `device_model` stand where Android registers `android_sdk` and
    /// `manufacturer`.
    @Test func theIPhoneSuperPropertiesHaveTheirOwnNames() {
        #expect(AnalyticsProperties.osVersion == "os_version")
        #expect(AnalyticsProperties.deviceModel == "device_model")
    }

    @Test func everyFixedValueKeepsItsAndroidSpelling() {
        #expect(AnalyticsValues.Source.app == "app")
        #expect(AnalyticsValues.Source.notification == "notification")

        #expect(AnalyticsValues.Form.sprig == "sprig")
        #expect(AnalyticsValues.Form.bud == "bud")
        #expect(AnalyticsValues.Form.bloom == "bloom")
        #expect(AnalyticsValues.Form.thicket == "thicket")
        #expect(AnalyticsValues.Form.grove == "grove")
        #expect(AnalyticsValues.Form.ancient == "ancient")
        #expect(AnalyticsValues.Form.celestial == "celestial")

        #expect(AnalyticsValues.Reason.gapScreenOn == "gap_screen_on")
        #expect(AnalyticsValues.Reason.gapLockedAppUsed == "gap_locked_app_used")

        #expect(AnalyticsValues.Kind.morning == "morning")
        #expect(AnalyticsValues.Kind.beforeDue == "before_due")
        #expect(AnalyticsValues.Kind.lastCall == "last_call")

        #expect(AnalyticsValues.Action.openApp == "open_app")
        #expect(AnalyticsValues.Action.markDone == "mark_done")

        #expect(AnalyticsValues.ProofType.manual == "manual")
        #expect(AnalyticsValues.ProofType.photo == "photo")

        #expect(AnalyticsValues.Setting.lockWindow == "lock_window")
        #expect(AnalyticsValues.Setting.habitRemoved == "habit_removed")
        #expect(AnalyticsValues.Setting.exceptionOn == "exception_on")
        #expect(AnalyticsValues.Setting.nightLock == "night_lock")
        #expect(AnalyticsValues.Setting.weeklyGoal == "weekly_goal")
        #expect(AnalyticsValues.Setting.promiseSwitch == "promise_switch")
    }

    /// The one property whose values differ from Android's, because the permissions do.
    @Test func thePermissionValuesAreTheIPhonePermissions() {
        #expect(AnalyticsValues.Permission.screenTime == "screen_time")
        #expect(AnalyticsValues.Permission.notifications == "notifications")
        #expect(AnalyticsValues.Permission.camera == "camera")
    }

    @Test func everyScreenKeepsItsAndroidName() {
        #expect(Screens.onboarding == "Onboarding")
        #expect(Screens.home == "Home")
        #expect(Screens.gallery == "Gallery")
        #expect(Screens.settings == "Settings")
        #expect(Screens.recap == "Recap")
        #expect(Screens.exceptions == "Exceptions")
        #expect(Screens.promises == "Your promises")
        #expect(Screens.addHabit == "Add habit")
        #expect(Screens.editHabit == "Edit habit")
        #expect(Screens.addWeeklyGoal == "Add weekly goal")
        #expect(Screens.editWeeklyGoal == "Edit weekly goal")
        #expect(Screens.permissions == "Permissions")
        #expect(Screens.history == "History")
        #expect(Screens.reveal == "Reveal")
        #expect(Screens.restore == "Restore")
        #expect(Screens.lock == "Lock")
        #expect(Screens.break == "Break")
        #expect(Screens.celebration == "Celebration")
    }

    /// A call site reads as the Android one does: a `Bool`, an `Int` and a `String` go in as they
    /// are, and reach the SDK as those three and nothing else.
    @Test func aPropertyValueIsABoolAnIntOrAString() {
        let properties: [String: any AnalyticsValue] = [
            AnalyticsProperties.beforeDue: true,
            AnalyticsProperties.minutesAfterLockStart: 42,
            AnalyticsProperties.source: AnalyticsValues.Source.app,
        ]
        #expect(properties.mapValues(\.analyticsScalar) == [
            "before_due": .bool(true),
            "minutes_after_lock_start": .int(42),
            "source": .string("app"),
        ])
    }
}
