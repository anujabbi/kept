package com.example.kept.core.domain

/** The first screen KEPT opens on (#319). The feature layer maps it to a route. */
enum class StartScreen { RESTORE, HOME, ONBOARDING }

/**
 * What KEPT does on launch after Android may have restored a backup (#319). Pure, so every row is a
 * unit test. "Pending" means Android restored a backup on this install and the person has not yet
 * chosen; an update from 2.3 (9) runs no restore and so is never pending.
 */
object RestoreRules {

    /** Something worth asking about came back: an active habit, or a finished onboarding. */
    fun hasData(activeHabits: Int, onboardingDone: Boolean): Boolean = activeHabits > 0 || onboardingDone

    /** Ask only when a restore brought data back; otherwise open as KEPT always has. */
    fun startScreen(restorePending: Boolean, hasData: Boolean, onboardingDone: Boolean): StartScreen = when {
        restorePending && hasData -> StartScreen.RESTORE
        onboardingDone -> StartScreen.HOME
        else -> StartScreen.ONBOARDING
    }

    /** "Restore what I had" opens where the person left off. */
    fun afterRestore(onboardingDone: Boolean): StartScreen = if (onboardingDone) StartScreen.HOME else StartScreen.ONBOARDING
}

/** What the restore brought back, as the question lists it. */
data class RestoreFound(val habitNames: List<String>, val streakDays: Int, val sprigs: Int)

/** The question's words (#319, planner's mockup). */
object RestoreCopy {
    const val LABEL = "KEPT"
    const val HEADLINE = "Welcome back."
    const val BODY = "KEPT was on this phone before, and Android brought back what you had."
    const val FOUND = "We found"
    const val START_FRESH = "Start fresh"
    const val RESTORE = "Restore what I had"
    const val NOTE = "Start fresh deletes these. You can't undo it."

    fun habits(n: Int): String = when (n) {
        0 -> "No habits"
        1 -> "1 habit"
        else -> "$n habits"
    }

    fun streak(days: Int): String = if (days <= 0) "No streak right now" else "$days day streak"

    /** Only when there are any. */
    fun sprigs(n: Int): String? = when {
        n <= 0 -> null
        n == 1 -> "and 1 Sprig in your collection"
        else -> "and $n Sprigs in your collection"
    }
}
