package com.budgetmane.app.notify

import android.content.Context

/**
 * The profile/release no-op for the debug-only spike trigger in `src/notifyDebug/`.
 */
internal object DebugHooks {
    @Suppress("UNUSED_PARAMETER")
    fun install(context: Context) = Unit
}
