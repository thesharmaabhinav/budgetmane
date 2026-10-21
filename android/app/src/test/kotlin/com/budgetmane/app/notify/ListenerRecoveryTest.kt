package com.budgetmane.app.notify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ListenerRecoveryTest {
    private var now = 0L
    private var toggles = 0

    private fun recovery(processStart: Long = 0L) = ListenerRecovery({ now }, processStart)

    private fun ListenerRecovery.run(enabled: Boolean = true) = recover(enabled) { toggles++ }

    @Test
    fun actsOnlyWhenAccessIsEnabled() {
        val r = recovery()
        now = 20_000L
        assertEquals(RecoveryOutcome.NOT_ENABLED, r.run(enabled = false))
        assertEquals(0, toggles)
    }

    @Test
    fun actsOnlyWhenDisconnectedForTenSecondsSinceProcessStart() {
        val r = recovery(processStart = 1_000L)
        now = 10_999L
        assertEquals(RecoveryOutcome.TOO_SOON, r.run())
        now = 11_000L
        assertEquals(RecoveryOutcome.TOGGLED, r.run())
        assertEquals(1, toggles)
    }

    @Test
    fun aConnectedListenerIsLeftAlone() {
        val r = recovery()
        r.onConnected()
        now = 100_000L
        assertTrue(r.isConnected)
        assertEquals(RecoveryOutcome.CONNECTED, r.run())
        assertEquals(0, toggles)
    }

    @Test
    fun aDisconnectRestartsTheTenSecondWait() {
        val r = recovery()
        r.onConnected()
        now = 100_000L
        r.onDisconnected()
        assertFalse(r.isConnected)
        now = 105_000L
        assertEquals(RecoveryOutcome.TOO_SOON, r.run())
        now = 110_000L
        assertEquals(RecoveryOutcome.TOGGLED, r.run())
    }

    @Test
    fun atMostOneToggleAMinute() {
        val r = recovery()
        now = 10_000L
        assertEquals(RecoveryOutcome.TOGGLED, r.run())
        now = 69_999L
        assertEquals(RecoveryOutcome.RATE_LIMITED, r.run())
        now = 70_000L
        assertEquals(RecoveryOutcome.TOGGLED, r.run())
        assertEquals(2, toggles)
    }

    @Test
    fun aFailingToggleThrowsAndIsStillRateLimited() {
        val r = recovery()
        now = 10_000L
        try {
            r.recover(true) { throw IllegalStateException("boom") }
            throw AssertionError("expected the toggle's exception")
        } catch (e: IllegalStateException) {
            assertEquals("boom", e.message)
        }
        assertEquals(RecoveryOutcome.RATE_LIMITED, r.run())
    }

    @Test
    fun cachedValueRefreshesAtMostOncePerTtl() {
        var loads = 0
        val cache = CachedValue<String?>(60_000L, { now }, { loads++; null })
        now = 0L
        cache.get()
        now = 59_999L
        cache.get()
        assertEquals(1, loads)
        now = 60_000L
        cache.get()
        assertEquals(2, loads)
    }
}
