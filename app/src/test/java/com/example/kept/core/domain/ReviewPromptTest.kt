package com.example.kept.core.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** When KEPT asks Google Play for a review (issue #270), and where the Settings row opens. */
class ReviewPromptTest {

    private val clear = ReviewPrompt.Surfaces()

    @Test fun a_kept_day_asks_once_ever() {
        assertTrue(ReviewPrompt.shouldAsk(ReviewPrompt.KEPT_DAY, emptySet(), clear))
        assertFalse("a later kept day", ReviewPrompt.shouldAsk(ReviewPrompt.KEPT_DAY, setOf(ReviewPrompt.KEPT_DAY), clear))
    }

    @Test fun every_form_after_sprig_is_its_own_moment_asked_once() {
        val keys = SprigForm.entries.mapNotNull { ReviewPrompt.formKey(it) }
        assertEquals("Bud, Bloom, Thicket, Grove, Ancient, Celestial", SprigForm.entries.size - 1, keys.toSet().size)
        assertNull("Sprig is where everyone starts, not a step up", ReviewPrompt.formKey(SprigForm.SPRIG))
        val bud = ReviewPrompt.formKey(SprigForm.BUD)
        assertTrue(ReviewPrompt.shouldAsk(bud, setOf(ReviewPrompt.KEPT_DAY), clear))
        assertFalse("Bud regained after a lost streak", ReviewPrompt.shouldAsk(bud, setOf(bud!!), clear))
        assertTrue("Bloom is new even after Bud", ReviewPrompt.shouldAsk(ReviewPrompt.formKey(SprigForm.BLOOM), setOf(bud), clear))
        assertFalse("no moment, no ask", ReviewPrompt.shouldAsk(null, emptySet(), clear))
    }

    @Test fun never_over_the_lock_screen_a_break_onboarding_or_a_moment() {
        val m = ReviewPrompt.KEPT_DAY
        assertFalse("lock screen or break", ReviewPrompt.shouldAsk(m, emptySet(), ReviewPrompt.Surfaces(lockOrBreak = true)))
        assertFalse("onboarding", ReviewPrompt.shouldAsk(m, emptySet(), ReviewPrompt.Surfaces(onboarding = true)))
        assertFalse("celebration or evolve overlay", ReviewPrompt.shouldAsk(m, emptySet(), ReviewPrompt.Surfaces(overlay = true)))
    }

    @Test fun the_play_store_app_when_one_handles_market_else_the_web_listing() {
        assertEquals("market://details?id=com.zenai.kept", PlayListing.uri(marketHandled = true))
        assertEquals("https://play.google.com/store/apps/details?id=com.zenai.kept", PlayListing.uri(marketHandled = false))
    }
}
