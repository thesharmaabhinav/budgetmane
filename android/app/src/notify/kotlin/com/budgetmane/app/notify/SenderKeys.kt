package com.budgetmane.app.notify

/**
 * The Kotlin port of `normalizeSender` (AD-9). The Dart original is
 * `lib/domain/parsing/rules/sender.dart`. Used only to decide whether a captured
 * message is kept.
 *
 * It trims, uppercases, strips the operator prefix `^[A-Z]{2}-` and then the TRAI
 * category suffix `-[PSTG]$`, so `VM-HDFCBK-T` becomes `HDFCBK`. The result is a
 * `senderKey` only when it matches `^[A-Z0-9-]{3,25}$`. It never filters `-P`
 * (promotional) headers: Dart does that when it drains.
 *
 * `test/fixtures/sender_normalisation.yaml` is the shared vector: the JVM test and the
 * Dart test (`test/domain/parsing/sender_test.dart`) both run it, so the two agree on
 * every case in it. Agreement is not proven for non-ASCII input: Kotlin `trim()` and
 * `uppercase(Locale.ROOT)` differ from Dart on some characters (U+FEFF, U+0085,
 * U+001C-U+001F, `ß`).
 */
object SenderKeys {
    private val operatorPrefix = Regex("^[A-Z]{2}-")
    private val categorySuffix = Regex("-[PSTG]$")
    private val validKey = Regex("^[A-Z0-9-]{3,25}$")

    /** The `senderKey` for [raw], or null when it is not a valid key. */
    fun normalize(raw: String): String? {
        val upper = raw.trim().uppercase(java.util.Locale.ROOT)
        val key = upper.replaceFirst(operatorPrefix, "").replaceFirst(categorySuffix, "")
        return if (validKey.matches(key)) key else null
    }

    /**
     * Whether a message from [address] is kept: its key is valid and exactly equal to
     * one in [mirror]. An empty mirror keeps nothing.
     */
    fun matches(address: String, mirror: Set<String>): Boolean {
        if (mirror.isEmpty()) return false
        val key = normalize(address) ?: return false
        return key in mirror
    }
}
