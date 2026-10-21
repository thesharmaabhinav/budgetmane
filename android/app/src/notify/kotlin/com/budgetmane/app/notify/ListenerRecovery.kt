package com.budgetmane.app.notify

/** What [ListenerRecovery.recover] did. */
enum class RecoveryOutcome(val wire: String) {
    /** Notification access is off; nothing to rebind. */
    NOT_ENABLED("notEnabled"),

    /** The listener is connected. */
    CONNECTED("connected"),

    /** Disconnected for less than [ListenerRecovery.DISCONNECTED_MS]. */
    TOO_SOON("tooSoon"),

    /** A toggle ran less than [ListenerRecovery.TOGGLE_INTERVAL_MS] ago. */
    RATE_LIMITED("rateLimited"),

    /** The component was disabled and re-enabled. */
    TOGGLED("toggled"),
}

/**
 * The process-wide `connected` flag and the recovery guard (AD-9 Recovery), as pure
 * logic over an injected monotonic clock ([nowMs], `SystemClock.elapsedRealtime` in
 * the app) and the process start time on that clock.
 *
 * [recover] toggles only when access is enabled, `connected` has been false for at
 * least [DISCONNECTED_MS] since process start (or since the last disconnect), and no
 * toggle ran in the last [TOGGLE_INTERVAL_MS]. It never uses `requestRebind`.
 */
class ListenerRecovery(
    private val nowMs: () -> Long,
    processStartMs: Long,
) {
    private val lock = Any()
    private var connected = false
    private var disconnectedSinceMs = processStartMs
    private var lastToggleMs: Long? = null

    val isConnected: Boolean get() = synchronized(lock) { connected }

    fun onConnected() = synchronized(lock) { connected = true }

    fun onDisconnected() = synchronized(lock) {
        if (connected) disconnectedSinceMs = nowMs()
        connected = false
    }

    /**
     * Runs [toggle] (disable then re-enable the component, back to back) when the
     * guard allows it. The toggle time is recorded before [toggle] runs, so a failing
     * toggle is rate-limited too; its exception propagates to the caller.
     */
    fun recover(accessEnabled: Boolean, toggle: () -> Unit): RecoveryOutcome {
        synchronized(lock) {
            if (!accessEnabled) return RecoveryOutcome.NOT_ENABLED
            if (connected) return RecoveryOutcome.CONNECTED
            val now = nowMs()
            if (now - disconnectedSinceMs < DISCONNECTED_MS) return RecoveryOutcome.TOO_SOON
            val last = lastToggleMs
            if (last != null && now - last < TOGGLE_INTERVAL_MS) {
                return RecoveryOutcome.RATE_LIMITED
            }
            lastToggleMs = now
        }
        toggle()
        return RecoveryOutcome.TOGGLED
    }

    companion object {
        const val DISCONNECTED_MS = 10_000L
        const val TOGGLE_INTERVAL_MS = 60_000L
    }
}

/**
 * A value loaded at most once per [ttlMs] on [nowMs] (the default SMS package,
 * refreshed at most once a minute). A null value is cached too.
 */
class CachedValue<T>(
    private val ttlMs: Long,
    private val nowMs: () -> Long,
    private val load: () -> T,
) {
    private val lock = Any()
    private var loadedAtMs: Long? = null
    private var value: T? = null

    fun get(): T = synchronized(lock) {
        val now = nowMs()
        val at = loadedAtMs
        if (at == null || now - at >= ttlMs) {
            value = load()
            loadedAtMs = now
        }
        @Suppress("UNCHECKED_CAST")
        value as T
    }
}
