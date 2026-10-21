package com.budgetmane.app.notify

/**
 * The Kotlin port of `normalizeSender` (AD-9). Story 3.1 adds the Dart original
 * (`lib/domain/parsing/rules/sender.dart`). Used only to decide whether a captured
 * message is kept.
 *
 * It trims, uppercases, strips the operator prefix `^[A-Z]{2}-` and then the TRAI
 * category suffix `-[PSTG]$`, so `VM-HDFCBK-T` becomes `HDFCBK`. The result is a
 * `senderKey` only when it matches `^[A-Z0-9-]{3,25}$`. It never filters `-P`
 * (promotional) headers: Dart does that when it drains.
 *
 * `test/fixtures/sender_normalisation.yaml` is the shared vector: the JVM test runs it
 * now, and Story 3.1 adds the Dart test over the same file so the two agree.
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
