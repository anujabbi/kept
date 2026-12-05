package com.example.kept.core.domain

/**
 * When KEPT asks Google Play for a review (issue #270): after the day-kept celebration is
 * carried on from, and after each Sprig-evolves "Carry on". Each moment asks at most once ever,
 * so a later kept day, or a form reached again after a lost streak, never asks again. Google
 * decides whether its sheet actually appears; KEPT never looks at the outcome.
 */
object ReviewPrompt {
    /** The first kept day's moment (any kept day, until it has asked once). */
    const val KEPT_DAY = "kept_day"

    /** A form's moment; none for Sprig, where every streak starts. */
    fun formKey(form: SprigForm): String? = if (form == SprigForm.SPRIG) null else "form_${form.name.lowercase()}"

    /**
     * What is in front of the user. [lockOrBreak]: the lock screen or a break (`LockActivity`)
     * covers KEPT. [overlay]: the celebration or the evolve moment is up.
     */
    data class Surfaces(val lockOrBreak: Boolean = false, val onboarding: Boolean = false, val overlay: Boolean = false)

    /** Ask for [moment] now: there is one, it has not asked before, and nothing blocks it. */
    fun shouldAsk(moment: String?, asked: Set<String>, surfaces: Surfaces): Boolean =
        moment != null && moment !in asked && !surfaces.lockOrBreak && !surfaces.onboarding && !surfaces.overlay
}

/** KEPT's Play listing (issue #270): the Play Store app when one handles `market://`, else the web page. */
object PlayListing {
    const val PACKAGE = "com.zenai.kept"
    const val MARKET = "market://details?id=$PACKAGE"
    const val WEB = "https://play.google.com/store/apps/details?id=$PACKAGE"

    fun uri(marketHandled: Boolean): String = if (marketHandled) MARKET else WEB
}
