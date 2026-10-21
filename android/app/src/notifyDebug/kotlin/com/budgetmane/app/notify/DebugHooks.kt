package com.budgetmane.app.notify

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.util.Log

/**
 * Story 3.8 spike trigger, compiled only into debug variants of notify flavors
 * (`src/notifyDebug/`; profile and release compile the no-op in `src/notifyNonDebug/`).
 *
 * `recoverListener()` toggles only after 10 s disconnected and at most once a minute,
 * and adb may not change the component state, so this forces the same toggle:
 *
 *     adb shell am broadcast -a com.budgetmane.app.debug.FORCE_RECOVER -p com.budgetmane.app
 *     adb shell am broadcast -a com.budgetmane.app.debug.FORCE_RECOVER -p com.budgetmane.app --el gapMs 10000
 *
 * `gapMs` > 0 is the gap test: disable, wait, enable. Results go to `BudgetManeSpike`.
 */
internal object DebugHooks {
    private const val ACTION = "com.budgetmane.app.debug.FORCE_RECOVER"
    private const val TAG = "BudgetManeSpike"
    private const val PERMISSION = "android.permission.DUMP"

    @Volatile private var installed = false

    fun install(context: Context) {
        if (installed) return
        synchronized(this) {
            if (installed) return
            val app = context.applicationContext
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    val gapMs = intent.getLongExtra("gapMs", 0L)
                    val pending = goAsync()
                    Thread {
                        try {
                            val before = NotifyRuntime.listenerEnabled(app)
                            Log.d(TAG, "forceRecover start gapMs=$gapMs enabled=$before")
                            NotifyRuntime.toggleListener(app, gapMs)
                            Log.d(
                                TAG,
                                "forceRecover done gapMs=$gapMs " +
                                    "enabled=${NotifyRuntime.listenerEnabled(app)}",
                            )
                        } catch (e: Exception) {
                            Log.d(TAG, "forceRecover failed: $e")
                        } finally {
                            pending.finish()
                        }
                    }.start()
                }
            }
            val filter = IntentFilter(ACTION)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                // Exported so adb's shell can send it, but only a sender holding DUMP
                // (the shell does; apps cannot) is delivered. Debug builds only.
                app.registerReceiver(receiver, filter, PERMISSION, null, Context.RECEIVER_EXPORTED)
            } else {
                app.registerReceiver(receiver, filter, PERMISSION, null)
            }
            installed = true
        }
    }
}
