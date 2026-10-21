package com.budgetmane.app.notify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationExtractorTest {
    private val user = PersonFields(name = "You", key = null)

    private fun fields(
        styleMessages: List<StyleMessageFields>? = null,
        title: String? = null,
        bigText: String? = null,
        text: String? = null,
        whenMs: Long = 1_000L,
        postTimeMs: Long = 2_000L,
        isGroupSummary: Boolean = false,
        styleUser: PersonFields? = user,
    ) = NotificationFields(
        sbnKey = "0|com.google.android.apps.messaging|1|null|10123",
        isGroupSummary = isGroupSummary,
        whenMs = whenMs,
        postTimeMs = postTimeMs,
        styleUser = if (styleMessages == null) null else styleUser,
        styleMessages = styleMessages,
        title = title,
        bigText = bigText,
        text = text,
    )

    @Test
    fun messagingStyleYieldsEachIncomingMessage() {
        val result = NotificationExtractor.extract(
            fields(
                styleMessages = listOf(
                    StyleMessageFields(PersonFields("VM-HDFCBK-T", null), "Rs 500 debited", 111L),
                    StyleMessageFields(PersonFields("VM-HDFCBK-T", "k1"), "Rs 20 credited", 222L),
                ),
                title = "VM-HDFCBK-T",
                text = "Rs 20 credited",
            ),
        )
        assertEquals(
            listOf(
                Triple("VM-HDFCBK-T", "Rs 500 debited", 111L),
                Triple("VM-HDFCBK-T", "Rs 20 credited", 222L),
            ),
            result.map { Triple(it.address, it.body, it.receivedAtMs) },
        )
        assertEquals(
            NotificationExtractor.styleSeenKey("VM-HDFCBK-T", "Rs 500 debited", 111L),
            result[0].seenKey,
        )
    }

    @Test
    fun aNullOrSelfSenderIsSkipped() {
        val result = NotificationExtractor.extract(
            fields(
                styleMessages = listOf(
                    StyleMessageFields(null, "my own reply", 1L),
                    StyleMessageFields(PersonFields("You", null), "also mine", 2L),
                    StyleMessageFields(PersonFields("VM-HDFCBK-T", null), "bank", 3L),
                ),
            ),
        )
        assertEquals(listOf("bank"), result.map { it.body })
    }

    @Test
    fun aSelfSenderMatchesByKeyWhenBothHaveOne() {
        val keyed = PersonFields("Me", "user-key")
        val result = NotificationExtractor.extract(
            fields(
                styleUser = keyed,
                styleMessages = listOf(
                    StyleMessageFields(PersonFields("Renamed me", "user-key"), "mine", 1L),
                    StyleMessageFields(PersonFields("Me", "other-key"), "not mine", 2L),
                ),
            ),
        )
        assertEquals(listOf("not mine"), result.map { it.body })
    }

    @Test
    fun aPlainNotificationUsesTitleAndBigTextElseText() {
        val big = NotificationExtractor.extract(
            fields(title = "JM-SBIINB-S", bigText = "full body", text = "short"),
        ).single()
        assertEquals("JM-SBIINB-S", big.address)
        assertEquals("full body", big.body)
        assertEquals(1_000L, big.receivedAtMs)

        val plain = NotificationExtractor.extract(
            fields(title = "JM-SBIINB-S", text = "short"),
        ).single()
        assertEquals("short", plain.body)
    }

    @Test
    fun aPlainNotificationFallsBackToPostTimeWhenWhenIsZero() {
        val message = NotificationExtractor.extract(
            fields(title = "HDFCBK", text = "body", whenMs = 0L, postTimeMs = 5_000L),
        ).single()
        assertEquals(5_000L, message.receivedAtMs)
    }

    @Test
    fun aPlainNotificationWithoutTitleOrBodyYieldsNothing() {
        assertTrue(NotificationExtractor.extract(fields(text = "body")).isEmpty())
        assertTrue(NotificationExtractor.extract(fields(title = "HDFCBK")).isEmpty())
    }

    @Test
    fun onlyTheDefaultSmsAppIsConsidered() {
        val messages = "com.google.android.apps.messaging"
        assertTrue(NotificationExtractor.fromDefaultSmsApp(messages, messages))
        assertFalse(NotificationExtractor.fromDefaultSmsApp("com.whatsapp", messages))
        assertFalse(NotificationExtractor.fromDefaultSmsApp(messages, null))
    }

    @Test
    fun aGroupSummaryIsSkipped() {
        assertTrue(
            NotificationExtractor.extract(
                fields(title = "HDFCBK", text = "2 new messages", isGroupSummary = true),
            ).isEmpty(),
        )
        assertTrue(
            NotificationExtractor.extract(
                fields(
                    isGroupSummary = true,
                    styleMessages = listOf(StyleMessageFields(PersonFields("HDFCBK", null), "b", 1L)),
                ),
            ).isEmpty(),
        )
    }

    @Test
    fun aRepostWithAChangedWhenReusesTheFirstSeenTime() {
        val first = NotificationExtractor.extract(fields(title = "HDFCBK", text = "b", whenMs = 100L))
            .single()
        val seen = mapOf(first.seenKey to first.receivedAtMs)
        val repost = NotificationExtractor.extract(
            fields(title = "HDFCBK", text = "b", whenMs = 900L),
        ) { seen[it] }.single()
        assertEquals(first.seenKey, repost.seenKey)
        assertEquals(100L, repost.receivedAtMs)
    }
}
