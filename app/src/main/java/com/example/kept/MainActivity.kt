package com.example.kept

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import com.example.kept.core.ui.enableDaybreakEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.example.kept.core.analytics.Analytics
import com.example.kept.core.domain.ReminderKind
import com.example.kept.core.notify.KeptNotifications
import com.example.kept.core.ui.KeptTheme
import com.example.kept.feature.app.AppViewModel
import com.example.kept.feature.app.KeptApp
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    @Inject lateinit var analytics: Analytics

    private val vm: AppViewModel by viewModels()
    private var pendingRoute by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableDaybreakEdgeToEdge()
        handleIntent(intent)
        setContent {
            val start by vm.startDestination.collectAsStateWithLifecycle()
            KeptTheme {
                start?.let { s ->
                    // Re-create the nav graph if the start destination changes (e.g. after seeding).
                    androidx.compose.runtime.key(s) {
                        KeptApp(
                            startDestination = s,
                            pendingRoute = pendingRoute,
                            consumeRoute = { pendingRoute = null },
                            analytics = analytics,
                            onRestoreSettled = vm::onResume,
                        )
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("seed", false) == true && BuildConfig.DEBUG_SEED) vm.seedDemo()
        // Debug-only: adb shell am start ... --ei lock_from 420 --ei due 1439 (minutes of day) to test the lock at any hour.
        if (BuildConfig.DEBUG_SEED && intent != null && (intent.hasExtra("lock_from") || intent.hasExtra("due"))) {
            vm.setLockWindow(intent.getIntExtra("lock_from", -1), intent.getIntExtra("due", -1))
        }
        intent?.getStringExtra(KeptNotifications.EXTRA_ROUTE)?.let { pendingRoute = it }
        // "Open KEPT" on a reminder has to be an activity PendingIntent (Android 12 forbids a
        // notification action starting an activity through a receiver), so the tap is reported here.
        intent?.getStringExtra(KeptNotifications.EXTRA_REMINDER_KIND)?.let { value ->
            intent.removeExtra(KeptNotifications.EXTRA_REMINDER_KIND)
            val kind = ReminderKind.entries.firstOrNull { it.eventValue == value } ?: return@let
            analytics.capture(
                "reminder_action_tapped",
                mapOf("kind" to kind.eventValue, "action" to "open_app"),
            )
        }
    }

    override fun onResume() {
        super.onResume()
        vm.onResume()
    }
}
