package com.example.kept.feature.app

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.example.kept.core.data.DebugSeeder
import com.example.kept.core.data.RestoreGate
import com.example.kept.core.data.db.HabitDao
import com.example.kept.core.data.RolloverRunner
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.RestoreRules
import com.example.kept.core.domain.StartScreen
import com.example.kept.core.lock.ForegroundWatcherService
import com.example.kept.core.work.WorkScheduler
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltViewModel
class AppViewModel @Inject constructor(
    @ApplicationContext private val ctx: Context,
    private val prefs: KeptPreferences,
    private val rollover: RolloverRunner,
    private val scheduler: WorkScheduler,
    private val seeder: DebugSeeder,
    private val restoreGate: RestoreGate,
    private val habits: HabitDao,
) : ViewModel() {

    private val _start = MutableStateFlow<String?>(null)
    val startDestination: StateFlow<String?> = _start

    init {
        viewModelScope.launch {
            val s = prefs.settings.first()
            var pending = restoreGate.isPending()
            val hasData = RestoreRules.hasData(habits.active().size, s.onboardingDone)
            // Restored but empty (#319): nothing to ask about, so the note goes and onboarding opens.
            if (pending && !hasData) {
                restoreGate.clear()
                pending = false
            }
            _start.value = routeFor(RestoreRules.startScreen(pending, hasData, s.onboardingDone))
        }
    }

    fun onResume() {
        viewModelScope.launch {
            // Nothing runs behind the restore question (#319): restored habits must not lock the
            // phone, roll days over or schedule reminders before the person has chosen. The
            // screen calls this again once they have.
            if (restoreGate.isPending()) return@launch
            val s = prefs.currentSettings()
            if (s.onboardingDone) {
                rollover.runPending()
                // No heartbeat write here (issue #2): the heartbeat means "the lock is being
                // enforced", and only the service, inside its tick and past the permission gate,
                // can say that. Refreshing it on resume hid a stopped lock from the watchdog and
                // moved the start of the stale window.
                ForegroundWatcherService.start(ctx)
                scheduler.scheduleAll()
            }
        }
    }

    /** Debug helper: -1 leaves a value unchanged. */
    fun setLockWindow(from: Int, due: Int) {
        viewModelScope.launch {
            prefs.updateSettings { it.copy(lockFromMinute = if (from >= 0) from else it.lockFromMinute, dueMinute = if (due >= 0) due else it.dueMinute) }
        }
    }

    fun seedDemo() {
        viewModelScope.launch {
            seeder.seedIfNeeded()
            _start.value = Routes.HOME
            onResume()
        }
    }
}

/** The nav route for a [StartScreen]. */
fun routeFor(screen: StartScreen): String = when (screen) {
    StartScreen.RESTORE -> Routes.RESTORE
    StartScreen.HOME -> Routes.HOME
    StartScreen.ONBOARDING -> Routes.ONBOARDING
}
