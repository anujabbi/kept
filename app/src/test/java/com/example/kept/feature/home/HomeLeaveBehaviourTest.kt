package com.example.kept.feature.home

import androidx.activity.ComponentActivity
import androidx.activity.addCallback
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import com.example.kept.core.ui.shots.Shot
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Back on Home asks "Leave KEPT?" before the app closes (#273). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w412dp-h915dp-420dpi")
class HomeLeaveBehaviourTest {

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private var left = 0
    private val celebrating = mutableStateOf(false)

    private fun show() {
        rule.setContent {
            Shot(1f) { HomeContent(HomeFixtures.state(2, 0), HomeActions(onLeave = { left++ }), celebrating = celebrating.value) }
        }
    }

    private fun back() {
        rule.runOnIdle { rule.activity.onBackPressedDispatcher.onBackPressed() }
        rule.mainClock.advanceTimeByFrame()
        rule.waitForIdle()
    }

    @Test fun backOnHomeAsksAndStayKeepsTheUserOnHome() {
        show()
        back()
        rule.onNodeWithText("Leave KEPT?").assertIsDisplayed()
        rule.onNodeWithText("Your lock keeps running.").assertIsDisplayed()
        rule.onNodeWithText("Stay").performClick()
        rule.onNodeWithText("Leave KEPT?").assertDoesNotExist()
        assertEquals(0, left)
    }

    @Test fun leaveClosesTheApp() {
        show()
        back()
        rule.onNodeWithTag("leave_confirm").performClick()
        assertEquals(1, left)
        rule.onNodeWithText("Leave KEPT?").assertDoesNotExist()
    }

    @Test fun backWithTheShieldCardOpenClosesItWithoutAsking() {
        show()
        rule.onNodeWithTag("home_shield").performClick()
        rule.onNodeWithTag("home_shield_card").assertExists()
        back()
        rule.onNodeWithTag("home_shield_card").assertDoesNotExist()
        rule.onNodeWithText("Leave KEPT?").assertDoesNotExist()
        back()
        rule.onNodeWithText("Leave KEPT?").assertIsDisplayed()
    }

    @Test fun backDuringTheCelebrationDoesNotAsk() {
        celebrating.value = true
        // The celebration's own Back sits under Home's in the dispatcher, as in the app, where
        // Home's nav entry registers after the activity-level celebration host.
        var celebrationClosed = 0
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.addCallback { celebrationClosed++ } }
        show()
        back()
        rule.onNodeWithText("Leave KEPT?").assertDoesNotExist()
        assertEquals(1, celebrationClosed)
    }
}
