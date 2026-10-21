package com.budgetmane.app.notify

import com.budgetmane.app.BuildConfig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pins the reply keys that `lib/data/sms/sms_channel_client.dart` decodes. */
class ChannelMapsTest {
    @Test
    fun pageHasTheKeysDartReads() {
        val map = ChannelMaps.page(
            PendingPage(
                epoch = 7L,
                messages = listOf(PendingMessage(1L, "VM-HDFCBK-T", "body", 42L)),
                more = true,
                dropped = 3L,
            ),
        )
        assertEquals(setOf("epoch", "messages", "more", "dropped"), map.keys)
        assertEquals(7L, map["epoch"])
        assertEquals(true, map["more"])
        assertEquals(3L, map["dropped"])
        @Suppress("UNCHECKED_CAST")
        val message = (map["messages"] as List<Map<String, Any>>).single()
        assertEquals(setOf("id", "address", "body", "receivedAtMs"), message.keys)
        assertEquals(
            mapOf("id" to 1L, "address" to "VM-HDFCBK-T", "body" to "body", "receivedAtMs" to 42L),
            message,
        )
    }

    @Test
    fun statusHasTheKeysDartReads() {
        val map = ChannelMaps.status(
            listenerEnabled = true,
            listenerConnected = false,
            apiLevel = 29,
            lowRam = true,
            hasDefaultSmsApp = false,
        )
        assertEquals(
            mapOf(
                "listenerEnabled" to true,
                "listenerConnected" to false,
                "apiLevel" to 29,
                "lowRam" to true,
                "hasDefaultSmsApp" to false,
            ),
            map,
        )
    }

    @Test
    fun fdroidHasNotify() {
        assertTrue(BuildConfig.HAS_NOTIFY)
    }
}
