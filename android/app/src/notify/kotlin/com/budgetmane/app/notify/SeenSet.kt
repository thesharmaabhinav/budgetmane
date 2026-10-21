package com.budgetmane.app.notify

/**
 * The last [capacity] kept messages, oldest first, each with the `receivedAtMs` it
 * was stored with (AD-9 Seen-set). Not thread-safe: [PendingStore] owns it and
 * guards it with its lock.
 */
class SeenSet(private val capacity: Int = CAPACITY) {
    private val entries = LinkedHashMap<String, Long>()

    operator fun contains(key: String): Boolean = key in entries

    /** The `receivedAtMs` stored for [key], or null when it is not in the set. */
    fun receivedAt(key: String): Long? = entries[key]

    /** Adds [key], evicting the oldest entry beyond [capacity]. */
    fun add(key: String, receivedAtMs: Long) {
        if (key in entries) return
        entries[key] = receivedAtMs
        while (entries.size > capacity) {
            entries.remove(entries.keys.first())
        }
    }

    val size: Int get() = entries.size

    /** Every entry, oldest first. */
    fun entries(): List<Pair<String, Long>> = entries.map { it.key to it.value }

    fun copy(): SeenSet = SeenSet(capacity).also { copy ->
        entries.forEach { (key, at) -> copy.entries[key] = at }
    }

    companion object {
        const val CAPACITY = 500
    }
}
