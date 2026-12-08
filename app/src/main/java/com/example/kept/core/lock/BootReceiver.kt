package com.example.kept.core.lock

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.example.kept.core.data.RestoreGate
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.work.WorkScheduler
import dagger.hilt.EntryPoint
import dagger.hilt.InstallIn
import dagger.hilt.android.EntryPointAccessors
import dagger.hilt.components.SingletonComponent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * Restarts the lock after a reboot or an app update. Uses an entry point instead of
 * @AndroidEntryPoint so a broadcast arriving before Hilt is ready (e.g. inside an instrumentation
 * process) is ignored rather than crashing.
 */
class BootReceiver : BroadcastReceiver() {

    @EntryPoint
    @InstallIn(SingletonComponent::class)
    interface Deps {
        fun prefs(): KeptPreferences
        fun scheduler(): WorkScheduler
        fun restoreGate(): RestoreGate
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val deps = runCatching { EntryPointAccessors.fromApplication(context.applicationContext, Deps::class.java) }.getOrNull() ?: return
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                // A bare scope has no handler, so anything thrown here would take the process down
                // during boot — the one moment KEPT has no user watching and no way to recover.
                runCatching {
                    val prefs = deps.prefs()
                    // Not while the restore question is open (#319): restored habits wait for a choice.
                    if (!deps.restoreGate().isPending() && prefs.currentSettings().onboardingDone) {
                        // No heartbeat write here either (issue #2). Only the service may claim the
                        // lock is being enforced, and it writes one within a second of starting. The
                        // time the phone was off cannot be mistaken for a gap on its own now: with no
                        // evidence of the phone being used, a stale heartbeat is Doze, not a gap.
                        ForegroundWatcherService.start(context)
                        deps.scheduler().scheduleAll()
                    }
                }.onFailure { Log.w(TAG, "boot restart failed", it) }
            } finally {
                pending.finish()
            }
        }
    }

    private companion object {
        const val TAG = "BootReceiver"
    }
}
