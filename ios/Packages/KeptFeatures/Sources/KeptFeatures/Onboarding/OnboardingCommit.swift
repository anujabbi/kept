// Port of feature/onboarding/OnboardingCommit.kt.

import KeptCore
import KeptData
import KeptUI

/// Steps the person walking onboarding sees after the welcome screen (#132, #164, #193, #218):
/// sign in, habits, lock window, shutdown time, exceptions, permissions, how Sprig works.
public let onboardingSteps = OnboardingCopy.steps

extension KeptData.Settings {
    /// What leaving the habits step records. Only the first-use date: the break length is not asked
    /// for during onboarding (issue #37), and the lock window is written by `onboardingLockWindow`
    /// only if the person moved it on the lock window step, and night lockdown by `onboardingShutdown`.
    public func onboardingDraft(_ today: LocalDate) -> KeptData.Settings {
        var draft = self
        draft.firstUseDate = firstUseDate ?? today
        return draft
    }

    /// The lock window step's answer (#132): `window` is nil when the person never moved it, and
    /// then the stored window (the defaults on a fresh install) stays exactly as it was.
    public func onboardingLockWindow(_ window: LockWindowRules.Window?) -> KeptData.Settings {
        guard let window else { return self }
        var moved = self
        moved.lockFromMinute = window.fromMinute
        moved.dueMinute = window.dueMinute
        return moved
    }

    /// The shutdown step's answer (#164, #218): Continue turns night lockdown on from `night`'s
    /// shutdown time until its phone-back time; Skip (`NightSetting.enabled` false) leaves it off.
    /// Written on "Start today" with the rest, like the lock window.
    public func onboardingShutdown(_ night: NightSetting) -> KeptData.Settings {
        var answered = self
        answered.nightLockEnabled = night.enabled
        if night.enabled {
            answered.nightFromMinute = night.fromMinute
            answered.nightUntilMinute = night.untilMinute
        }
        return answered
    }

    /// What "Start today" records: the draft, onboarding marked done at its last step, and the
    /// first-landing card armed so Home shows it once (issue #41).
    public func onboardingFinished(_ today: LocalDate) -> KeptData.Settings {
        var finished = onboardingDraft(today)
        finished.onboardingDone = true
        finished.onboardingStep = onboardingSteps
        finished.firstLandingPending = true
        return finished
    }
}

extension OnboardingState {
    /// What Continue on the habits step writes through `HabitRepository.replaceAll`: the every-day habits only (#205).
    public func dailyHabitRows(_ nowMillis: Int) -> [HabitEntity] {
        daily.map {
            HabitEntity(title: $0.title, iconKey: $0.iconKey, proofType: $0.proofType, targetValue: $0.targetValue, unit: $0.unit, createdAt: nowMillis)
        }
    }

    /// The some-days habits as the weekly goals "Start today" writes with
    /// `WeeklyGoalRepository.replaceAll` (#205). Each carries its habit's target (Exercise 30 min); a
    /// photo habit has none, since weekly goals have no photo proof (owner, 25 Nov 2026).
    public var weeklyGoalPlans: [WeeklyGoalSpec] {
        chosen.compactMap { habit in
            // `weekly` is the habits with a days count, so none is dropped here.
            guard let days = daysOf(habit.title) else { return nil }
            let photo = habit.proofType == .photo
            return WeeklyGoalSpec(title: habit.title, daysPerWeek: days, targetValue: photo ? nil : habit.targetValue, unit: photo ? nil : habit.unit)
        }
    }
}
