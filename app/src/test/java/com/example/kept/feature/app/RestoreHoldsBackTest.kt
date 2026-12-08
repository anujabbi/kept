package com.example.kept.feature.app

import android.app.AlarmManager
import android.app.Application
import android.content.Intent
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.example.kept.core.data.DebugSeeder
import com.example.kept.core.data.HabitRepository
import com.example.kept.core.data.RestoreGate
import com.example.kept.core.data.RolloverRunner
import com.example.kept.core.data.TimeSource
import com.example.kept.core.data.db.HabitDao
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.ProofType
import com.example.kept.core.lock.BootReceiver
import com.example.kept.core.lock.ForegroundWatcherService
import com.example.kept.core.work.WorkScheduler
import com.example.kept.TestViewModels
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dagger.hilt.android.testing.HiltTestApplication
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import javax.inject.Inject

/**
 * Nothing runs behind the restore question (#319, plan item 2; review on PR #320). With restored
 * data and the note pending, a resume and a boot start no lock service, arm no reminders and roll
 * no day over; once the person has chosen, the same calls do all three. Real Hilt graph.
 */
@HiltAndroidTest
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = HiltTestApplication::class)
class RestoreHoldsBackTest {

    @get:Rule val hilt = HiltAndroidRule(this)

    @Inject lateinit var prefs: KeptPreferences
    @Inject lateinit var habits: HabitRepository
    @Inject lateinit var habitDao: HabitDao
    @Inject lateinit var gate: RestoreGate
    @Inject lateinit var rollover: RolloverRunner
    @Inject lateinit var scheduler: WorkScheduler
    @Inject lateinit var seeder: DebugSeeder
    @Inject lateinit var time: TimeSource

    private val app = ApplicationProvider.getApplicationContext<Application>()
    private val vms = TestViewModels()

    @Before fun setUp() {
        hilt.inject()
        // What a restore brings back: a finished onboarding, a habit, days not yet rolled over.
        runBlocking {
            prefs.clearAll()
            prefs.updateSettings { it.copy(onboardingDone = true, firstUseDate = time.today().minusDays(3)) }
            habits.addHabit("Read", "book", ProofType.MANUAL, 1, "")
        }
        gate.markRestored()
        shadowOf(app).clearStartedServices()
    }

    @After fun tearDown() {
        vms.clear()
        gate.clear()
    }

    private fun idle(until: () -> Boolean = { false }) {
        val end = System.currentTimeMillis() + 3_000
        do {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(50)
        } while (!until() && System.currentTimeMillis() < end)
    }

    private fun startedLock(): Boolean = generateSequence { shadowOf(app).nextStartedService }
        .any { it.component?.className == ForegroundWatcherService::class.java.name }

    /** `scheduleAll` arms the reminder alarms (WorkManager is not set up under the test app). */
    private fun alarms(): Int = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms.size
    private fun rolledOver(): Boolean = runBlocking { prefs.currentSprig().lastRolloverDate != null }

    private fun resume() = vms.create { AppViewModel(app, prefs, rollover, scheduler, seeder, gate, habitDao) }.onResume()

    @Test fun a_resume_while_the_question_is_pending_runs_nothing() {
        resume()
        idle()
        assertTrue("lock service started", !startedLock())
        assertEquals("alarms armed", 0, alarms())
        assertNull("rolled over", runBlocking { prefs.currentSprig().lastRolloverDate })
    }

    @Test fun once_chosen_a_resume_starts_the_lock_schedules_and_rolls_over() {
        gate.clear()
        resume()
        idle { rolledOver() && alarms() > 0 }
        assertTrue("lock service not started", startedLock())
        assertTrue("no alarms armed", alarms() > 0)
        assertEquals(time.today().minusDays(1), runBlocking { prefs.currentSprig().lastRolloverDate })
    }

    private fun boot() = app.sendBroadcast(Intent(Intent.ACTION_BOOT_COMPLETED).setClass(app, BootReceiver::class.java))

    @Test fun a_boot_while_the_question_is_pending_does_nothing() {
        boot()
        idle()
        assertTrue("lock service started", !startedLock())
        assertEquals("alarms armed", 0, alarms())
    }

    @Test fun once_chosen_a_boot_restarts_the_lock() {
        gate.clear()
        boot()
        var started = false
        idle { started = started || startedLock(); started && alarms() > 0 }
        assertTrue("lock service not started", started)
        assertTrue("no alarms armed", alarms() > 0)
    }
}
