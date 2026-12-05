package com.example.kept.core.review

import android.app.Activity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.ReviewPrompt
import com.google.android.play.core.ktx.launchReview
import com.google.android.play.core.ktx.requestReview
import com.google.android.play.core.review.ReviewManager
import kotlinx.coroutines.CancellationException
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Asks Google Play for its in-app review sheet at a moment (issue #270), if [ReviewPrompt] says
 * so. The moment is remembered as asked before the request goes out, so it never asks twice even
 * if the request fails. The result is never looked at: Google quotas the sheet and reports the
 * same whether the user rated, dismissed or saw nothing, and a failure is swallowed.
 */
@Singleton
class ReviewPrompter @Inject constructor(
    private val prefs: KeptPreferences,
    private val manager: ReviewManager,
) {
    /**
     * [activity] is KEPT's own; when it is not resumed, the lock screen or a break
     * (`LockActivity`, its own task) is in front of it. [overlayShowing]: the celebration or the
     * evolve moment is still up.
     */
    suspend fun ask(activity: Activity, moment: String?, overlayShowing: Boolean) {
        try {
            val resumed = (activity as? LifecycleOwner)?.lifecycle?.currentState?.isAtLeast(Lifecycle.State.RESUMED) == true
            val surfaces = ReviewPrompt.Surfaces(
                lockOrBreak = !resumed,
                onboarding = !prefs.currentSettings().onboardingDone,
                overlay = overlayShowing,
            )
            if (!ReviewPrompt.shouldAsk(moment, prefs.reviewMomentsAsked(), surfaces)) return
            if (moment == null || !prefs.claimReviewMoment(moment)) return
            val info = manager.requestReview()
            if (activity.isFinishing || activity.isDestroyed) return
            manager.launchReview(activity, info)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            // Play missing, offline, or over quota: carry on exactly as if it had worked.
        }
    }
}
