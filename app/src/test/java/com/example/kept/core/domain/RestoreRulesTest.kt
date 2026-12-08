package com.example.kept.core.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Where KEPT opens after Android may have restored a backup (#319), and the copy's branches. */
class RestoreRulesTest {

    @Test fun an_update_from_2_3_opens_home_without_asking() {
        // No restore ran, so nothing is pending, however much data there is.
        assertEquals(StartScreen.HOME, RestoreRules.startScreen(restorePending = false, hasData = true, onboardingDone = true))
    }

    @Test fun a_fresh_install_opens_onboarding() {
        assertEquals(StartScreen.ONBOARDING, RestoreRules.startScreen(restorePending = false, hasData = false, onboardingDone = false))
    }

    @Test fun a_restore_with_data_asks_first() {
        assertEquals(StartScreen.RESTORE, RestoreRules.startScreen(restorePending = true, hasData = true, onboardingDone = true))
        assertEquals(StartScreen.RESTORE, RestoreRules.startScreen(restorePending = true, hasData = true, onboardingDone = false))
    }

    @Test fun a_restore_with_nothing_in_it_opens_onboarding_without_asking() {
        assertEquals(StartScreen.ONBOARDING, RestoreRules.startScreen(restorePending = true, hasData = false, onboardingDone = false))
    }

    @Test fun once_chosen_it_opens_as_usual() {
        assertEquals(StartScreen.HOME, RestoreRules.startScreen(restorePending = false, hasData = true, onboardingDone = true))
        assertEquals(StartScreen.ONBOARDING, RestoreRules.startScreen(restorePending = false, hasData = true, onboardingDone = false))
    }

    @Test fun data_is_an_active_habit_or_a_finished_onboarding() {
        assertTrue(RestoreRules.hasData(activeHabits = 2, onboardingDone = false))
        assertTrue(RestoreRules.hasData(activeHabits = 0, onboardingDone = true))
        assertFalse(RestoreRules.hasData(activeHabits = 0, onboardingDone = false))
    }

    @Test fun restore_lands_where_the_person_left_off() {
        assertEquals(StartScreen.HOME, RestoreRules.afterRestore(onboardingDone = true))
        assertEquals(StartScreen.ONBOARDING, RestoreRules.afterRestore(onboardingDone = false))
    }

    @Test fun one_habit_is_singular() {
        assertEquals("1 habit", RestoreCopy.habits(1))
        assertEquals("2 habits", RestoreCopy.habits(2))
        assertEquals("No habits", RestoreCopy.habits(0))
    }

    @Test fun no_streak_says_so() {
        assertEquals("No streak right now", RestoreCopy.streak(0))
        assertEquals("1 day streak", RestoreCopy.streak(1))
        assertEquals("12 day streak", RestoreCopy.streak(12))
    }

    @Test fun the_sprig_clause_only_when_there_are_sprigs() {
        assertNull(RestoreCopy.sprigs(0))
        assertEquals("and 1 Sprig in your collection", RestoreCopy.sprigs(1))
        assertEquals("and 3 Sprigs in your collection", RestoreCopy.sprigs(3))
    }
}
