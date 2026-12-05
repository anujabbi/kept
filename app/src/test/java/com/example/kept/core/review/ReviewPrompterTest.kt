package com.example.kept.core.review

import android.app.Activity
import androidx.activity.ComponentActivity
import androidx.test.core.app.ApplicationProvider
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.ReviewPrompt
import com.example.kept.core.domain.SprigForm
import com.google.android.gms.tasks.Task
import com.google.android.gms.tasks.Tasks
import com.google.android.play.core.review.ReviewInfo
import com.google.android.play.core.review.ReviewManager
import com.google.android.play.core.review.testing.FakeReviewManager
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.android.controller.ActivityController
import org.robolectric.annotation.Config

/**
 * The review flow behind the two moments (issue #270), with Play's [FakeReviewManager] and the
 * real preferences: each moment asks at most once ever, never while KEPT is covered, onboarding
 * or a moment's overlay is up, and a failing flow is swallowed.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class ReviewPrompterTest {

    private val ctx = ApplicationProvider.getApplicationContext<android.app.Application>()
    private val prefs = KeptPreferences(ctx)
    private lateinit var controller: ActivityController<ComponentActivity>
    private val activity: Activity get() = controller.get()

    /** Counts launches on top of Play's fake; [fail] makes the request itself fail. */
    private class Counting(val fail: Boolean = false) : ReviewManager {
        private val fake = FakeReviewManager(ApplicationProvider.getApplicationContext())
        var requested = 0
        var launched = 0
        override fun requestReviewFlow(): Task<ReviewInfo> {
            requested++
            return if (fail) Tasks.forException(RuntimeException("Play is not there")) else fake.requestReviewFlow()
        }
        override fun launchReviewFlow(activity: Activity, info: ReviewInfo): Task<Void> {
            launched++
            return fake.launchReviewFlow(activity, info)
        }
    }

    @Before fun setUp() = runBlocking {
        prefs.clearAll()
        prefs.updateSettings { it.copy(onboardingDone = true) }
        controller = Robolectric.buildActivity(ComponentActivity::class.java).setup()
    }

    @After fun tearDown() {
        controller.pause().stop().destroy()
    }

    @Test fun the_first_kept_day_asks_once_and_a_later_one_does_not() = runBlocking {
        val play = Counting()
        val prompter = ReviewPrompter(prefs, play)
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        assertEquals("the flow is requested", 1, play.requested)
        assertEquals("and launched", 1, play.launched)
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        assertEquals("a later kept day does not ask again", 1, play.requested)
    }

    @Test fun each_new_form_asks_once_and_a_regained_one_does_not() = runBlocking {
        val play = Counting()
        val prompter = ReviewPrompter(prefs, play)
        for (form in listOf(SprigForm.BUD, SprigForm.BLOOM, SprigForm.THICKET, SprigForm.GROVE, SprigForm.ANCIENT, SprigForm.CELESTIAL)) {
            prompter.ask(activity, ReviewPrompt.formKey(form), overlayShowing = false)
        }
        assertEquals("one per form", 6, play.launched)
        // Streak lost, Bud and Bloom reached again.
        prompter.ask(activity, ReviewPrompt.formKey(SprigForm.BUD), overlayShowing = false)
        prompter.ask(activity, ReviewPrompt.formKey(SprigForm.BLOOM), overlayShowing = false)
        assertEquals(6, play.requested)
        assertEquals("remembered in the preferences store", 6, prefs.reviewMomentsAsked().size)
    }

    @Test fun nothing_is_asked_over_an_overlay_during_onboarding_or_while_kept_is_covered() = runBlocking {
        val play = Counting()
        val prompter = ReviewPrompter(prefs, play)
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = true)

        prefs.updateSettings { it.copy(onboardingDone = false) }
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        prefs.updateSettings { it.copy(onboardingDone = true) }

        // The lock screen or a break (LockActivity) in front: KEPT's own activity is paused.
        controller.pause()
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        controller.resume()

        assertEquals("never requested", 0, play.requested)
        assertEquals("and not used up: the next clear moment still asks", emptySet<String>(), prefs.reviewMomentsAsked())
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        assertEquals(1, play.launched)
    }

    @Test fun a_failing_flow_is_swallowed_and_counts_as_asked() = runBlocking {
        val play = Counting(fail = true)
        val prompter = ReviewPrompter(prefs, play)
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        assertEquals(1, play.requested)
        assertEquals("nothing to launch", 0, play.launched)
        prompter.ask(activity, ReviewPrompt.KEPT_DAY, overlayShowing = false)
        assertEquals("no retry, no message", 1, play.requested)
    }
}
