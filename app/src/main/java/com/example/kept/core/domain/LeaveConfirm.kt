package com.example.kept.core.domain

/**
 * "Leave KEPT?" (#273): Back on Home asks before the app closes. Owner decision 4 Dec 2026, against
 * Android's advice on exit confirmations; the body line is a departure from the issue
 * (DECISIONS.md). Leaving never stops the lock: the foreground service enforces it.
 */
object LeaveConfirm {
    const val TITLE = "Leave KEPT?"
    const val BODY = "Your lock keeps running."
    const val STAY = "Stay"
    const val LEAVE = "Leave"

    /**
     * Whether Back asks instead of closing the app: only on Home, and only when nothing over it
     * (the shield card, the celebration) has its own Back to close first. Everywhere else the
     * handler is off, so normal and predictive back are untouched.
     */
    fun backAsks(onHome: Boolean, shieldOpen: Boolean, celebrating: Boolean): Boolean =
        onHome && !shieldOpen && !celebrating
}
