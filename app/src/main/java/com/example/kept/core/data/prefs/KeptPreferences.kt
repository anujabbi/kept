package com.example.kept.core.data.prefs

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.core.stringSetPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.example.kept.core.domain.NightWindow
import com.example.kept.core.domain.SprigState
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import java.time.LocalDate
import javax.inject.Inject
import javax.inject.Singleton

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "kept_prefs")

data class Settings(
    val onboardingDone: Boolean = false,
    val onboardingStep: Int = 0,
    val lockFromMinute: Int = 7 * 60,
    val dueMinute: Int = 21 * 60,
    val breakDurationMin: Int = 30,
    val firstUseDate: LocalDate? = null,
    val remindersEnabled: Boolean = true,
    val seeded: Boolean = false,
    val lastServiceHeartbeat: Long = 0,
    val pendingRecapDate: String? = null,
    /**
     * ISO date of a day that was finished on time and has not had its celebration shown yet
     * (issue #9). Stored rather than raised as an in-memory event so a day finished from a
     * notification action, with no process alive to see it, still celebrates on next open.
     */
    val celebrationPendingDate: String? = null,
    /**
     * ISO date the "Promise kept" moment last played, in KEPT or on the lock screen (issue #130).
     * It plays once per day across both: see `MomentRules`.
     */
    val celebrationShownDate: String? = null,
    /**
     * "Send anonymous usage data" (issue #10). On by default; off calls `PostHog.optOut()` and
     * mutes the wrapper. Stored here rather than read back from the SDK so the Settings switch has
     * a flow to follow and so the preference survives a build with no project token.
     */
    val analyticsEnabled: Boolean = true,
    /**
     * True from "Start today" until Home has shown its one-time "you're all set" card (issue #41).
     * Only [onboardingFinished] sets it; an absent key reads as false, so an install whose
     * onboarding finished before the card existed never sees it.
     */
    val firstLandingPending: Boolean = false,
    /**
     * Night lockdown (issue #164): apps lock from [nightFromMinute] until [nightUntilMinute] every
     * night, habits done or not. Off for a new install and for an upgrade (an absent key reads as
     * off); midnight is minute 0.
     */
    val nightLockEnabled: Boolean = false,
    val nightFromMinute: Int = NightWindow.DEFAULT_FROM,
    val nightUntilMinute: Int = NightWindow.DEFAULT_UNTIL,
)

@Singleton
class KeptPreferences @Inject constructor(@ApplicationContext private val context: Context) {

    private object K {
        val ONBOARDING_DONE = booleanPreferencesKey("onboarding_done")
        val ONBOARDING_STEP = intPreferencesKey("onboarding_step")
        val LOCK_FROM = intPreferencesKey("lock_from_minute")
        val DUE = intPreferencesKey("due_minute")
        val BREAK_MIN = intPreferencesKey("break_duration_min")
        val FIRST_USE = stringPreferencesKey("first_use_date")
        val REMINDERS = booleanPreferencesKey("reminders_enabled")
        val SEEDED = booleanPreferencesKey("seeded")
        val HEARTBEAT = longPreferencesKey("service_heartbeat")
        val PENDING_RECAP = stringPreferencesKey("pending_recap_date")
        val PENDING_CELEBRATION = stringPreferencesKey("pending_celebration_date")
        val SHOWN_CELEBRATION = stringPreferencesKey("shown_celebration_date")
        val ANALYTICS = booleanPreferencesKey("analytics_enabled")
        val FIRST_LANDING_PENDING = booleanPreferencesKey("first_landing_pending")
        val NIGHT_ENABLED = booleanPreferencesKey("night_lock_enabled")
        val NIGHT_FROM = intPreferencesKey("night_from_minute")
        val NIGHT_UNTIL = intPreferencesKey("night_until_minute")
        val MUST_DO_NOTIFIED = stringSetPreferencesKey("weekly_must_do_notified")
        val REVIEW_ASKED = stringSetPreferencesKey("review_moments_asked")

        val LEVEL = intPreferencesKey("sprig_level")
        val STREAK = intPreferencesKey("sprig_streak")
        val BEST_STREAK = intPreferencesKey("sprig_best_streak")
        val SHIELD = booleanPreferencesKey("sprig_shield")
        val SHIELD_WEEK = stringPreferencesKey("sprig_shield_week")
        val LAST_ROLLOVER = stringPreferencesKey("sprig_last_rollover")
        val WILTED = booleanPreferencesKey("sprig_wilted")
        val LEVEL_GRANTED = stringPreferencesKey("sprig_level_granted_date")
    }

    private fun Preferences.toSettings() = Settings(
        onboardingDone = this[K.ONBOARDING_DONE] ?: false,
        onboardingStep = this[K.ONBOARDING_STEP] ?: 0,
        lockFromMinute = this[K.LOCK_FROM] ?: (7 * 60),
        dueMinute = this[K.DUE] ?: (21 * 60),
        breakDurationMin = this[K.BREAK_MIN] ?: 30,
        firstUseDate = this[K.FIRST_USE]?.let(LocalDate::parse),
        remindersEnabled = this[K.REMINDERS] ?: true,
        seeded = this[K.SEEDED] ?: false,
        lastServiceHeartbeat = this[K.HEARTBEAT] ?: 0L,
        pendingRecapDate = this[K.PENDING_RECAP],
        celebrationPendingDate = this[K.PENDING_CELEBRATION],
        celebrationShownDate = this[K.SHOWN_CELEBRATION],
        analyticsEnabled = this[K.ANALYTICS] ?: true,
        firstLandingPending = this[K.FIRST_LANDING_PENDING] ?: false,
        nightLockEnabled = this[K.NIGHT_ENABLED] ?: false,
        nightFromMinute = this[K.NIGHT_FROM] ?: NightWindow.DEFAULT_FROM,
        nightUntilMinute = this[K.NIGHT_UNTIL] ?: NightWindow.DEFAULT_UNTIL,
    )

    private fun Preferences.toSprig() = SprigState(
        level = this[K.LEVEL] ?: 1,
        streakDays = this[K.STREAK] ?: 0,
        bestStreak = this[K.BEST_STREAK] ?: 0,
        shieldAvailable = this[K.SHIELD] ?: true,
        shieldWeekKey = this[K.SHIELD_WEEK] ?: "",
        lastRolloverDate = this[K.LAST_ROLLOVER]?.let(LocalDate::parse),
        wilted = this[K.WILTED] ?: false,
        levelGrantedDate = this[K.LEVEL_GRANTED],
    )

    val settings: Flow<Settings> = context.dataStore.data.map { it.toSettings() }
    val sprigState: Flow<SprigState> = context.dataStore.data.map { it.toSprig() }

    suspend fun currentSettings(): Settings = settings.first()
    suspend fun currentSprig(): SprigState = sprigState.first()

    suspend fun updateSettings(block: (Settings) -> Settings) {
        context.dataStore.edit { p ->
            val n = block(p.toSettings())
            p[K.ONBOARDING_DONE] = n.onboardingDone
            p[K.ONBOARDING_STEP] = n.onboardingStep
            p[K.LOCK_FROM] = n.lockFromMinute
            p[K.DUE] = n.dueMinute
            p[K.BREAK_MIN] = n.breakDurationMin
            n.firstUseDate?.let { p[K.FIRST_USE] = it.toString() }
            p[K.REMINDERS] = n.remindersEnabled
            p[K.SEEDED] = n.seeded
            p[K.HEARTBEAT] = n.lastServiceHeartbeat
            if (n.pendingRecapDate == null) p.remove(K.PENDING_RECAP) else p[K.PENDING_RECAP] = n.pendingRecapDate
            if (n.celebrationPendingDate == null) p.remove(K.PENDING_CELEBRATION) else p[K.PENDING_CELEBRATION] = n.celebrationPendingDate
            if (n.celebrationShownDate == null) p.remove(K.SHOWN_CELEBRATION) else p[K.SHOWN_CELEBRATION] = n.celebrationShownDate
            p[K.ANALYTICS] = n.analyticsEnabled
            p[K.FIRST_LANDING_PENDING] = n.firstLandingPending
            p[K.NIGHT_ENABLED] = n.nightLockEnabled
            p[K.NIGHT_FROM] = n.nightFromMinute
            p[K.NIGHT_UNTIL] = n.nightUntilMinute
        }
    }

    /**
     * Takes the pending recap for the caller: its date, and nothing is pending any more, or null
     * when there was none. Read and cleared in one edit, so the answer is what is stored now and
     * each rollover's recap is handed out once (issue #188).
     */
    suspend fun claimPendingRecap(): String? {
        var date: String? = null
        context.dataStore.edit { p -> date = p.remove(K.PENDING_RECAP) }
        return date
    }

    suspend fun updateSprig(block: (SprigState) -> SprigState) {
        context.dataStore.edit { p ->
            val n = block(p.toSprig())
            p[K.LEVEL] = n.level
            p[K.STREAK] = n.streakDays
            p[K.BEST_STREAK] = n.bestStreak
            p[K.SHIELD] = n.shieldAvailable
            p[K.SHIELD_WEEK] = n.shieldWeekKey
            if (n.lastRolloverDate == null) p.remove(K.LAST_ROLLOVER) else p[K.LAST_ROLLOVER] = n.lastRolloverDate.toString()
            p[K.WILTED] = n.wilted
            if (n.levelGrantedDate == null) p.remove(K.LEVEL_GRANTED) else p[K.LEVEL_GRANTED] = n.levelGrantedDate
        }
    }

    /** Test helper: wipe everything. */
    suspend fun clearAll() {
        context.dataStore.edit { it.clear() }
    }

    suspend fun heartbeat(now: Long) {
        context.dataStore.edit { it[K.HEARTBEAT] = now }
    }

    /**
     * The must-do notification's once-a-day marks (issue #165): weekly goal id to the ISO date it
     * was last posted for. Stored, not kept in memory, so a restart of the process in the middle
     * of a must-do day does not post it a second time. Not part of [Settings]: nothing shows it.
     */
    suspend fun mustDoNotified(): Map<Long, String> = context.dataStore.data.first()[K.MUST_DO_NOTIFIED].orEmpty().toMustDoMarks()

    /** Records that [goalId]'s notification was posted for [date]; marks for other dates are dropped. */
    suspend fun markMustDoNotified(goalId: Long, date: String) {
        context.dataStore.edit { p ->
            val kept = p[K.MUST_DO_NOTIFIED].orEmpty().toMustDoMarks().filterValues { it == date }
            p[K.MUST_DO_NOTIFIED] = (kept + (goalId to date)).map { (id, d) -> "$id=$d" }.toSet()
        }
    }

    /**
     * The moments that have already asked Google Play for a review (#270, `ReviewPrompt` keys).
     * Not part of [Settings]: nothing shows it.
     */
    suspend fun reviewMomentsAsked(): Set<String> = context.dataStore.data.first()[K.REVIEW_ASKED].orEmpty()

    /** Marks [moment] as asked; true only for the call that marked it, so two callers cannot both ask. */
    suspend fun claimReviewMoment(moment: String): Boolean {
        var claimed = false
        context.dataStore.edit { p ->
            val asked = p[K.REVIEW_ASKED].orEmpty()
            if (moment !in asked) {
                p[K.REVIEW_ASKED] = asked + moment
                claimed = true
            }
        }
        return claimed
    }

    private fun Set<String>.toMustDoMarks(): Map<Long, String> = mapNotNull { e ->
        val id = e.substringBefore('=').toLongOrNull() ?: return@mapNotNull null
        id to e.substringAfter('=')
    }.toMap()
}
