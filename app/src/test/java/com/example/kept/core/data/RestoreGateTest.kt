package com.example.kept.core.data

import android.content.Context
import android.content.ContextWrapper
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** The note a restore leaves for the next launch (#319). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class RestoreGateTest {

    @get:Rule val tmp = TemporaryFolder()

    @Test fun no_note_is_not_pending() {
        assertFalse(RestoreGate(tmp.root).isPending())
    }

    @Test fun marked_is_pending_until_cleared() {
        val gate = RestoreGate(File(tmp.root, "no_backup"))
        gate.markRestored()
        assertTrue(gate.isPending())
        gate.clear()
        assertFalse(gate.isPending())
    }

    /** The real hook: Android calls `onRestoreFinished` once a restore has written KEPT's files. */
    @Test fun the_backup_agent_leaves_the_note_when_a_restore_finishes() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        val agent = KeptBackupAgent()
        ContextWrapper::class.java.getDeclaredMethod("attachBaseContext", Context::class.java)
            .apply { isAccessible = true }
            .invoke(agent, ctx)
        val gate = RestoreGate(ctx.noBackupFilesDir)
        gate.clear()
        agent.onRestoreFinished()
        assertTrue(gate.isPending())
        gate.clear()
    }
}
