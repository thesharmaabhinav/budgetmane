package com.budgetmane.app.notify

import java.io.File
import java.io.IOException
import java.nio.file.Files
import kotlin.random.Random
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class PendingStoreTest {
    private lateinit var dir: File
    private lateinit var file: File

    @Before
    fun setUp() {
        dir = Files.createTempDirectory("pending-store").toFile()
        file = File(dir, PendingStore.FILE_NAME)
    }

    @After
    fun tearDown() {
        dir.deleteRecursively()
    }

    private fun store(seed: Int = 1) = PendingStore(file, Random(seed))

    private var nextKey = 0

    /** A plain notification from [address] with [body], posted at [whenMs]. */
    private fun plain(
        address: String = "VM-HDFCBK-T",
        body: String = "Rs 100 debited",
        whenMs: Long = 1_000L,
        sbnKey: String = "sbn-${nextKey++}",
    ) = NotificationFields(
        sbnKey = sbnKey,
        isGroupSummary = false,
        whenMs = whenMs,
        postTimeMs = whenMs,
        styleUser = null,
        styleMessages = null,
        title = address,
        bigText = null,
        text = body,
    )

    private fun styled(vararg messages: Triple<String, String, Long>) = NotificationFields(
        sbnKey = "sbn-${nextKey++}",
        isGroupSummary = false,
        whenMs = 1L,
        postTimeMs = 1L,
        styleUser = PersonFields("You", null),
        styleMessages = messages.map { (a, b, t) -> StyleMessageFields(PersonFields(a, null), b, t) },
        title = null,
        bigText = null,
        text = null,
    )

    @Test
    fun keepsOnlyMirroredSendersAndShortBodies() {
        val s = store()
        assertEquals(0, s.offer(plain()))
        s.setMirror(listOf("HDFCBK"))
        assertEquals(1, s.offer(plain(body = "a")))
        assertEquals(0, s.offer(plain(address = "HDFCBKX", body = "b")))
        assertEquals(0, s.offer(plain(address = "+919876543210", body = "c")))
        assertEquals(0, s.offer(plain(body = "x".repeat(PendingStore.MAX_BODY_LENGTH + 1))))
        assertEquals(1, s.offer(plain(body = "y".repeat(PendingStore.MAX_BODY_LENGTH))))
        // No -P filtering in Kotlin.
        assertEquals(1, s.offer(plain(address = "VM-HDFCBK-P", body = "promo")))
        assertEquals(listOf("VM-HDFCBK-T", "VM-HDFCBK-T", "VM-HDFCBK-P"), s.pending().map { it.address })
    }

    @Test
    fun idsIncreaseMonotonicallyAndAreNeverReusedWithinAnEpoch() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        s.offer(plain(body = "1"))
        s.offer(plain(body = "2"))
        val first = s.pending().map { it.id }
        assertEquals(listOf(1L, 2L), first)
        assertTrue(s.ack(s.epoch, first))
        s.clear()
        s.offer(plain(body = "3"))
        val reloaded = store(seed = 99)
        reloaded.offer(plain(body = "4"))
        assertEquals(listOf(3L, 4L), reloaded.pending().map { it.id })
        assertEquals(s.epoch, reloaded.epoch)
    }

    @Test
    fun stateSurvivesAReload() {
        val s = store()
        s.setMirror(listOf("HDFCBK", "SBIINB"))
        s.offer(styled(Triple("JM-SBIINB-S", "credit", 42L)))
        val reloaded = store(seed = 7)
        assertEquals(s.epoch, reloaded.epoch)
        assertEquals(setOf("HDFCBK", "SBIINB"), reloaded.mirror)
        assertEquals(listOf(PendingMessage(1, "JM-SBIINB-S", "credit", 42L)), reloaded.pending())
        assertEquals(1, reloaded.seenSize)
        // The reloaded seen-set still skips the same message.
        assertEquals(0, reloaded.offer(styled(Triple("JM-SBIINB-S", "credit", 42L))))
    }

    @Test
    fun anUnreadableFileStartsANewEpoch() {
        val s = store(seed = 1)
        s.setMirror(listOf("HDFCBK"))
        s.offer(plain())
        val oldEpoch = s.epoch
        file.writeBytes(byteArrayOf(1, 2, 3, 4, 5, 6, 7, 8, 9, 10))
        val fresh = store(seed = 2)
        assertNotEquals(oldEpoch, fresh.epoch)
        assertTrue(fresh.pending().isEmpty())
        assertTrue(fresh.mirror.isEmpty())
        // Old acks become no-ops.
        assertFalse(fresh.ack(oldEpoch, listOf(1L)))
    }

    @Test
    fun aCorruptedByteFailsTheChecksum() {
        val s = store(seed = 1)
        s.setMirror(listOf("HDFCBK"))
        s.offer(plain())
        val bytes = file.readBytes()
        bytes[bytes.size / 2] = (bytes[bytes.size / 2].toInt() xor 0x55).toByte()
        file.writeBytes(bytes)
        val fresh = store(seed = 2)
        assertNotEquals(s.epoch, fresh.epoch)
        assertTrue(fresh.pending().isEmpty())
    }

    @Test
    fun aMissingFileStartsANewEpochAndWritesIt() {
        assertFalse(file.exists())
        val s = store()
        val epoch = s.epoch
        assertTrue(file.isFile)
        assertEquals(epoch, store(seed = 5).epoch)
    }

    @Test
    fun staleEpochAckAndAckDroppedAreNoOps() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        repeat(PendingStore.MAX_PENDING + 3) { s.offer(plain(body = "m$it")) }
        val stale = s.epoch + 1
        assertFalse(s.ack(stale, listOf(4L, 5L)))
        assertFalse(s.ackDropped(stale, 3))
        assertEquals(PendingStore.MAX_PENDING, s.pending().size)
        assertEquals(3L, s.dropped)
    }

    @Test
    fun ackRemovesExactlyTheGivenIds() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        repeat(4) { s.offer(plain(body = "m$it")) }
        assertTrue(s.ack(s.epoch, listOf(2L, 4L, 99L)))
        assertEquals(listOf(1L, 3L), s.pending().map { it.id })
    }

    @Test
    fun theCapDropsTheOldestAndCountsThem() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        repeat(PendingStore.MAX_PENDING) { s.offer(plain(body = "m$it")) }
        assertEquals(0L, s.dropped)
        s.offer(plain(body = "m-last"))
        val pending = s.pending()
        assertEquals(PendingStore.MAX_PENDING, pending.size)
        assertEquals(1L, s.dropped)
        assertEquals("m1", pending.first().body)
        assertEquals("m-last", pending.last().body)
        assertTrue(s.ackDropped(s.epoch, 5))
        assertEquals(0L, s.dropped)
    }

    @Test
    fun ackDroppedSubtractsAtMostDropped() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        repeat(PendingStore.MAX_PENDING + 3) { s.offer(plain(body = "m$it")) }
        assertTrue(s.ackDropped(s.epoch, 2))
        assertEquals(1L, s.dropped)
        assertEquals(1L, store(seed = 3).dropped)
    }

    @Test
    fun fetchPagesByIdAndCapsAt500() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        repeat(600) { s.offer(plain(body = "m$it")) }
        val first = s.fetch(afterId = 0, limit = 1000)
        assertEquals(s.epoch, first.epoch)
        assertEquals(500, first.messages.size)
        assertTrue(first.more)
        assertEquals((1L..500L).toList(), first.messages.map { it.id })
        val second = s.fetch(afterId = first.messages.last().id, limit = 500)
        assertEquals(100, second.messages.size)
        assertFalse(second.more)
        assertEquals(501L, second.messages.first().id)
        assertEquals(3, s.fetch(afterId = 0, limit = 3).messages.size)
    }

    @Test
    fun clearPendingKeepsTheSeenSetAndEpoch() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        repeat(PendingStore.MAX_PENDING + 1) { s.offer(plain(body = "m$it", sbnKey = "k$it")) }
        val epoch = s.epoch
        val seen = s.seenSize
        s.clear()
        assertTrue(s.pending().isEmpty())
        assertEquals(0L, s.dropped)
        assertEquals(epoch, s.epoch)
        assertEquals(seen, s.seenSize)
        // A message seen before the clear is still skipped.
        assertEquals(0, s.offer(plain(body = "m${PendingStore.MAX_PENDING}", sbnKey = "k${PendingStore.MAX_PENDING}")))
    }

    @Test
    fun aMirrorReplacementNeverDeletesPending() {
        val s = store()
        assertTrue(s.setMirror(listOf("HDFCBK")))
        s.offer(plain())
        assertFalse(s.setMirror(emptyList()))
        assertEquals(1, s.pending().size)
        // An empty mirror keeps nothing new.
        assertEquals(0, s.offer(plain(body = "new")))
        assertTrue(s.setMirror(listOf("SBIINB")))
        assertFalse(s.setMirror(listOf("SBIINB")))
        assertTrue(s.setMirror(listOf("SBIINB", "HDFCBK")))
        assertEquals(1, s.pending().size)
    }

    @Test
    fun aRepostWithAChangedWhenIsStoredOnce() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        assertEquals(1, s.offer(plain(sbnKey = "same", whenMs = 100L)))
        assertEquals(0, s.offer(plain(sbnKey = "same", whenMs = 900L)))
        assertEquals(listOf(100L), s.pending().map { it.receivedAtMs })
    }

    @Test
    fun aMessagingStyleRepostIsStoredOnce() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        assertEquals(1, s.offer(styled(Triple("VM-HDFCBK-T", "a", 10L))))
        assertEquals(1, s.offer(styled(Triple("VM-HDFCBK-T", "a", 10L), Triple("VM-HDFCBK-T", "b", 20L))))
        assertEquals(listOf("a", "b"), s.pending().map { it.body })
    }

    @Test
    fun aFailedWriteThrowsAndChangesNothing() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        s.offer(plain(body = "first", sbnKey = "a"))
        val before = file.readBytes()
        // A directory where the temp file goes makes the write fail.
        val tmp = File(file.path + ".tmp")
        assertTrue(tmp.mkdir())
        try {
            s.offer(plain(body = "second", sbnKey = "b"))
            throw AssertionError("expected IOException")
        } catch (_: IOException) {
            // expected
        }
        assertEquals(listOf(PendingMessage(1, "VM-HDFCBK-T", "first", 1_000L)), s.pending())
        assertEquals(1, s.seenSize)
        assertTrue(before.contentEquals(file.readBytes()))

        tmp.delete()
        assertEquals(1, s.offer(plain(body = "second", sbnKey = "b")))
        // The failed attempt used no id, and the success persists.
        assertEquals(listOf(1L, 2L), store(seed = 9).pending().map { it.id })
        assertEquals(2, store(seed = 9).seenSize)
    }

    @Test
    fun anExactPendingDuplicateIsSkipped() {
        val s = store()
        s.setMirror(listOf("HDFCBK"))
        assertEquals(1, s.offer(plain(sbnKey = "one", whenMs = 7L)))
        // Same (address, body, receivedAtMs) under another notification key.
        assertEquals(0, s.offer(plain(sbnKey = "two", whenMs = 7L)))
        assertEquals(1, s.pending().size)
    }
}
