package com.budgetmane.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pins the `appVersion` reply that `lib/data/platform/platform_channel_client.dart` decodes. */
class PlatformChannelTest {
    @Test
    fun appVersionReplyHasTheKeysAndTypesDartReads() {
        val map = PlatformChannel.appVersionReply()
        assertEquals(setOf("name", "buildNumber"), map.keys)
        val name = map["name"]
        assertTrue(name is String)
        assertEquals(BuildConfig.VERSION_NAME, name)
        val buildNumber = map["buildNumber"]
        assertTrue(buildNumber is Int)
        assertEquals(BuildConfig.BUILD_NUMBER, buildNumber)
    }
}
