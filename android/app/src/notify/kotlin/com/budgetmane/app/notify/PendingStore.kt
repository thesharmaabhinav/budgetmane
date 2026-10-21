package com.budgetmane.app.notify

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.zip.CRC32
import kotlin.random.Random

/** One raw captured message waiting for Dart. */
data class PendingMessage(
    val id: Long,
    val address: String,
    val body: String,
    val receivedAtMs: Long,
)

/** A page of [PendingStore.fetch]. */
data class PendingPage(
    val epoch: Long,
    val messages: List<PendingMessage>,
    val more: Boolean,
    val dropped: Long,
)

/**
 * The native capture buffer (AD-9 Store): pending messages, the sender-key mirror and
 * the seen-set, in one file under `noBackupFilesDir` (AD-2: disposable transport
 * state, never backed up, never read to derive a value).
 *
 * The app uses one process-wide instance ([NotifyRuntime.store]). Every operation runs
 * under one lock, loads the file first if it has not been loaded, and writes each
 * change atomically (temp file, fsync, rename) before the lock is released. A failed
 * write leaves the in-memory state as it was and throws [IOException].
 *
 * Ids increase monotonically within an [epoch], a random 64-bit value that is only
 * regenerated when the file is missing or unreadable; ids are never reused within an
 * epoch. The file format is hand-written (no `org.json`) and ends with a CRC32.
 */
class PendingStore(
    private val file: File,
    private val random: Random = Random.Default,
) {
    private val lock = Any()
    private var state: State? = null

    private class State(
        val epoch: Long,
        var nextId: Long,
        var dropped: Long,
        var mirror: Set<String>,
        val seen: SeenSet,
        val pending: ArrayList<PendingMessage>,
    ) {
        /** Set by a change that must be written; never copied. */
        var dirty = false

        fun copy() = State(epoch, nextId, dropped, mirror, seen.copy(), ArrayList(pending))
    }

    /** Loads the file now if it has not been loaded yet. */
    fun load() {
        synchronized(lock) { current() }
    }

    val epoch: Long get() = synchronized(lock) { current().epoch }

    /**
     * Extracts the messages in [fields], skips those already in the seen-set, keeps
     * those whose sender matches the mirror and whose body is at most
     * [MAX_BODY_LENGTH] characters, and appends them. Returns how many were stored.
     */
    fun offer(fields: NotificationFields): Int = mutate { s ->
        val candidates = NotificationExtractor.extract(fields) { s.seen.receivedAt(it) }
        var stored = 0
        for (c in candidates) {
            if (c.seenKey in s.seen) continue
            if (c.body.length > MAX_BODY_LENGTH) continue
            if (!SenderKeys.matches(c.address, s.mirror)) continue
            s.seen.add(c.seenKey, c.receivedAtMs)
            s.dirty = true
            val duplicate = s.pending.any {
                it.address == c.address && it.body == c.body && it.receivedAtMs == c.receivedAtMs
            }
            if (duplicate) continue
            s.pending.add(PendingMessage(s.nextId++, c.address, c.body, c.receivedAtMs))
            stored++
            while (s.pending.size > MAX_PENDING) {
                s.pending.removeAt(0)
                s.dropped++
            }
        }
        stored
    }

    /** Messages with `id > afterId`, ordered by id, at most `limit` (1–[MAX_PAGE]). */
    fun fetch(afterId: Long, limit: Int): PendingPage = synchronized(lock) {
        val s = current()
        val pageSize = limit.coerceIn(1, MAX_PAGE)
        val after = s.pending.filter { it.id > afterId }
        PendingPage(s.epoch, after.take(pageSize), after.size > pageSize, s.dropped)
    }

    /** Removes exactly [ids]; a no-op returning false when [epoch] is stale. */
    fun ack(epoch: Long, ids: Collection<Long>): Boolean = mutate { s ->
        if (epoch != s.epoch) return@mutate false
        val set = ids.toHashSet()
        if (s.pending.removeAll { it.id in set }) s.dirty = true
        true
    }

    /** Subtracts `min(n, dropped)`; a no-op returning false when [epoch] is stale. */
    fun ackDropped(epoch: Long, n: Long): Boolean = mutate { s ->
        if (epoch != s.epoch) return@mutate false
        val subtract = n.coerceIn(0, s.dropped)
        if (subtract > 0) {
            s.dropped -= subtract
            s.dirty = true
        }
        true
    }

    /** Empties the pending messages and resets `dropped`; keeps the seen-set and epoch. */
    fun clear() = mutate { s ->
        if (s.pending.isNotEmpty() || s.dropped != 0L) {
            s.pending.clear()
            s.dropped = 0
            s.dirty = true
        }
    }

    /**
     * Replaces the mirror with [keys]. Pending messages are never deleted. Returns
     * whether the replacement added a key (the caller then re-runs the Connect pass).
     */
    fun setMirror(keys: Collection<String>): Boolean = mutate { s ->
        val next = keys.toSet()
        val added = (next - s.mirror).isNotEmpty()
        if (next != s.mirror) {
            s.mirror = next
            s.dirty = true
        }
        added
    }

    val mirror: Set<String> get() = synchronized(lock) { current().mirror }

    val dropped: Long get() = synchronized(lock) { current().dropped }

    val seenSize: Int get() = synchronized(lock) { current().seen.size }

    /** Every pending message, oldest first. */
    fun pending(): List<PendingMessage> = synchronized(lock) { current().pending.toList() }

    private fun <T> mutate(change: (State) -> T): T = synchronized(lock) {
        val next = current().copy()
        val result = change(next)
        if (next.dirty) {
            write(next)
            next.dirty = false
            state = next
        }
        result
    }

    private fun current(): State = state ?: read().also { state = it }

    private fun read(): State {
        // A read IOException propagates (the file may be fine; retry later). Only a file
        // that was read but does not decode starts a new epoch.
        val bytes = if (file.isFile) file.readBytes() else null
        if (bytes != null) {
            try {
                return decode(bytes)
            } catch (_: Exception) {
                // Unreadable: start a new epoch below; old acks become no-ops.
            }
        }
        val fresh = State(newEpoch(), 1, 0, emptySet(), SeenSet(), ArrayList())
        try {
            write(fresh)
        } catch (_: IOException) {
            // Kept in memory; the next change retries the write.
        }
        return fresh
    }

    private fun newEpoch(): Long {
        var value = random.nextLong()
        while (value == 0L) value = random.nextLong()
        return value
    }

    private fun write(s: State) {
        val bytes = encode(s)
        file.parentFile?.mkdirs()
        val tmp = File(file.path + ".tmp")
        try {
            FileOutputStream(tmp).use { out ->
                out.write(bytes)
                out.flush()
                out.fd.sync()
            }
            // POSIX rename (Android) replaces the target atomically; on Android a failed
            // rename leaves the target untouched. Only hosts whose rename does not
            // replace (the Windows JVM in unit tests) take the delete-then-rename fallback.
            if (!tmp.renameTo(file)) {
                if (isAndroid) throw IOException("Could not replace ${file.path}")
                file.delete()
                if (!tmp.renameTo(file)) throw IOException("Could not replace ${file.path}")
            }
        } catch (e: IOException) {
            tmp.delete()
            throw e
        }
    }

    private val isAndroid: Boolean
        get() = System.getProperty("java.vm.name") == "Dalvik"

    private fun encode(s: State): ByteArray {
        val buffer = ByteArrayOutputStream()
        DataOutputStream(buffer).use { out ->
            out.writeInt(MAGIC)
            out.writeInt(VERSION)
            out.writeLong(s.epoch)
            out.writeLong(s.nextId)
            out.writeLong(s.dropped)
            out.writeInt(s.mirror.size)
            s.mirror.forEach { out.writeString(it) }
            val seen = s.seen.entries()
            out.writeInt(seen.size)
            seen.forEach { (key, at) ->
                out.writeString(key)
                out.writeLong(at)
            }
            out.writeInt(s.pending.size)
            s.pending.forEach {
                out.writeLong(it.id)
                out.writeString(it.address)
                out.writeString(it.body)
                out.writeLong(it.receivedAtMs)
            }
        }
        val body = buffer.toByteArray()
        val crc = CRC32().apply { update(body) }.value
        return body + ByteArrayOutputStream().also {
            DataOutputStream(it).use { out -> out.writeLong(crc) }
        }.toByteArray()
    }

    private fun decode(bytes: ByteArray): State {
        if (bytes.size < 8) throw IOException("Truncated store")
        val body = bytes.copyOfRange(0, bytes.size - 8)
        val expected = DataInputStream(ByteArrayInputStream(bytes, bytes.size - 8, 8)).readLong()
        if (CRC32().apply { update(body) }.value != expected) throw IOException("Bad CRC")
        DataInputStream(ByteArrayInputStream(body)).use { input ->
            if (input.readInt() != MAGIC || input.readInt() != VERSION) {
                throw IOException("Unknown store format")
            }
            val epoch = input.readLong()
            val nextId = input.readLong()
            val dropped = input.readLong()
            val mirror = LinkedHashSet<String>()
            repeat(input.readCount()) { mirror += input.readString() }
            val seen = SeenSet()
            repeat(input.readCount()) { seen.add(input.readString(), input.readLong()) }
            val pending = ArrayList<PendingMessage>()
            repeat(input.readCount()) {
                pending += PendingMessage(
                    id = input.readLong(),
                    address = input.readString(),
                    body = input.readString(),
                    receivedAtMs = input.readLong(),
                )
            }
            if (input.available() != 0) throw IOException("Trailing bytes")
            return State(epoch, nextId, dropped, mirror, seen, pending)
        }
    }

    private fun DataOutputStream.writeString(value: String) {
        val utf8 = value.toByteArray(Charsets.UTF_8)
        writeInt(utf8.size)
        write(utf8)
    }

    private fun DataInputStream.readCount(): Int {
        val n = readInt()
        if (n < 0 || n > available()) throw IOException("Bad count $n")
        return n
    }

    private fun DataInputStream.readString(): String {
        val utf8 = ByteArray(readCount())
        readFully(utf8)
        return String(utf8, Charsets.UTF_8)
    }

    companion object {
        const val MAX_PENDING = 2000
        const val MAX_PAGE = 500
        const val MAX_BODY_LENGTH = 4000
        const val FILE_NAME = "sms_pending.bin"
        private const val MAGIC = 0x424D5053 // "BMPS"
        private const val VERSION = 1
    }
}
