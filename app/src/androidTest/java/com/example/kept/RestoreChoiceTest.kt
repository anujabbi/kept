package com.example.kept

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.example.kept.core.data.RestoreGate
import com.example.kept.core.data.db.HabitEntity
import com.example.kept.core.data.db.KeptDatabase
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.ProofType
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import javax.inject.Inject

/**
 * The question after Android restored a backup (#319), in the real app: restored data plus the
 * note the backup agent leaves, then launch, check the question comes first, and tap each choice.
 */
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class RestoreChoiceTest {
    @get:Rule(order = 0) val hilt = HiltAndroidRule(this)
    @get:Rule(order = 1) val compose = createEmptyComposeRule()

    @Inject lateinit var db: KeptDatabase
    @Inject lateinit var prefs: KeptPreferences
    @Inject lateinit var gate: RestoreGate

    @Before fun setUp() {
        hilt.inject()
        resetAppState(db, prefs)
        runBlocking {
            db.habitDao().insert(HabitEntity(title = "Exercise", iconKey = "run", proofType = ProofType.MANUAL, targetValue = 1, unit = "times", sortOrder = 0, createdAt = 0))
            db.habitDao().insert(HabitEntity(title = "Read", iconKey = "book", proofType = ProofType.MANUAL, targetValue = 1, unit = "times", sortOrder = 1, createdAt = 0))
            prefs.updateSettings { it.copy(onboardingDone = true) }
            prefs.updateSprig { it.copy(streakDays = 12) }
        }
        gate.markRestored()
    }

    @After fun tearDown() {
        gate.clear()
        resetAppState(db, prefs)
    }

    private fun waitForTag(tag: String) =
        compose.waitUntil(10_000) { compose.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty() }

    @Test fun start_fresh_deletes_the_restored_data_and_opens_the_welcome() {
        ActivityScenario.launch(MainActivity::class.java).use {
            waitForTag("restore_found")
            compose.onNodeWithText("Welcome back.").assertIsDisplayed()
            compose.onNodeWithText("2 habits").assertIsDisplayed()
            compose.onNodeWithTag("restore_start_fresh").performClick()
            waitForTag("onboarding_welcome")
            runBlocking {
                assertTrue(db.habitDao().active().isEmpty())
                assertFalse(prefs.currentSettings().onboardingDone)
                assertEquals(0, prefs.currentSprig().streakDays)
            }
            assertFalse(gate.isPending())
        }
    }

    @Test fun restore_keeps_the_data_and_opens_home() {
        ActivityScenario.launch(MainActivity::class.java).use {
            waitForTag("restore_found")
            compose.onNodeWithTag("restore_keep").performClick()
            compose.waitUntil(10_000) { compose.onAllNodes(androidx.compose.ui.test.hasText("Exercise")).fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("restore").assertDoesNotExist()
            runBlocking { assertEquals(2, db.habitDao().active().size) }
            assertFalse(gate.isPending())
        }
    }
}
