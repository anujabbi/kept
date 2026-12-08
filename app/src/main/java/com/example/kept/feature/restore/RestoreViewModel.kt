package com.example.kept.feature.restore

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.example.kept.core.data.LocalDataWiper
import com.example.kept.core.data.RestoreGate
import com.example.kept.core.data.db.GalleryDao
import com.example.kept.core.data.db.HabitDao
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.RestoreFound
import com.example.kept.core.domain.RestoreRules
import com.example.kept.core.domain.StartScreen
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/**
 * The question after a restore (#319): what came back, and the two choices. Each choice clears the
 * [RestoreGate] last, so it is asked again only if the app dies before the choice is done.
 */
@HiltViewModel
class RestoreViewModel @Inject constructor(
    private val habits: HabitDao,
    private val gallery: GalleryDao,
    private val prefs: KeptPreferences,
    private val gate: RestoreGate,
    private val wiper: LocalDataWiper,
) : ViewModel() {

    private val _found = MutableStateFlow<RestoreFound?>(null)
    val found: StateFlow<RestoreFound?> = _found.asStateFlow()

    /** Where to go once a choice is done; null until then. */
    private val _chosen = MutableStateFlow<StartScreen?>(null)
    val chosen: StateFlow<StartScreen?> = _chosen.asStateFlow()

    private var busy = false

    init {
        viewModelScope.launch {
            _found.value = RestoreFound(
                habitNames = habits.active().map { it.title },
                streakDays = prefs.currentSprig().streakDays,
                sprigs = gallery.count(),
            )
        }
    }

    fun startFresh() = choose {
        wiper.wipe()
        StartScreen.ONBOARDING
    }

    fun restore() = choose { RestoreRules.afterRestore(prefs.currentSettings().onboardingDone) }

    /** One choice only: a second tap while the first is running does nothing. */
    private fun choose(work: suspend () -> StartScreen) {
        if (busy) return
        busy = true
        viewModelScope.launch {
            val next = work()
            gate.clear()
            _chosen.value = next
        }
    }
}
