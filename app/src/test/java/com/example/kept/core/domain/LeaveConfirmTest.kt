package com.example.kept.core.domain

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** When Back on Home asks "Leave KEPT?" instead of closing the app (#273). */
class LeaveConfirmTest {

    @Test fun `back asks only on Home with nothing open over it`() {
        assertTrue(LeaveConfirm.backAsks(onHome = true, shieldOpen = false, celebrating = false))
        assertFalse("another tab or page keeps its own back", LeaveConfirm.backAsks(onHome = false, shieldOpen = false, celebrating = false))
        assertFalse("the shield card closes first", LeaveConfirm.backAsks(onHome = true, shieldOpen = true, celebrating = false))
        assertFalse("the celebration closes first", LeaveConfirm.backAsks(onHome = true, shieldOpen = false, celebrating = true))
        assertFalse(LeaveConfirm.backAsks(onHome = false, shieldOpen = true, celebrating = true))
    }
}
