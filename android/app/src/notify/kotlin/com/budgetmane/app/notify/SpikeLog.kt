package com.budgetmane.app.notify

import android.app.Notification
import android.os.Build
import android.service.notification.StatusBarNotification
import android.util.Log
import com.budgetmane.app.BuildConfig

/**
 * Story 3.8 device-spike logging (`docs/spikes/notification-listener.md`). Debug
 * builds only: every call is a no-op when `BuildConfig.DEBUG` is false, and R8 strips
 * it from release builds. The listener calls [posted] only for the default SMS
 * package, so no other app's notification is ever logged. Bodies are logged as
 * lengths, never as text. Titles and sender names are logged only when they
 * normalise to a valid `senderKey`; others (contact names, numbers) are redacted, and
 * a person key is logged only as `<set>`.
 *
 * Read it with `adb logcat -s BudgetManeSpike`.
 */
internal object SpikeLog {
    private const val TAG = "BudgetManeSpike"

    fun posted(sbn: StatusBarNotification, fields: NotificationFields) {
        if (!BuildConfig.DEBUG) return
        val template = sbn.notification.extras
            ?.getString(Notification.EXTRA_TEMPLATE) ?: "none"
        val line = buildString {
            append("post api=").append(Build.VERSION.SDK_INT)
            append(" pkg=").append(sbn.packageName)
            append(" key=").append(sbn.key)
            append(" template=").append(template)
            append(" summary=").append(fields.isGroupSummary)
            append(" when=").append(fields.whenMs)
            append(" postTime=").append(fields.postTimeMs)
            append(" title=").append(name(fields.title))
            append(" bigTextLen=").append(fields.bigText?.length)
            append(" textLen=").append(fields.text?.length)
            val messages = fields.styleMessages
            if (messages == null) {
                append(" style=none")
            } else {
                append(" style=MessagingStyle user=").append(person(fields.styleUser))
                messages.forEachIndexed { i, m ->
                    append(" | msg").append(i)
                    append(" sender=").append(person(m.sender))
                    append(" ts=").append(m.timestampMs)
                    append(" len=").append(m.text?.length)
                }
            }
        }
        Log.d(TAG, line)
    }

    fun connection(connected: Boolean) {
        if (!BuildConfig.DEBUG) return
        Log.d(TAG, "listener connected=$connected api=${Build.VERSION.SDK_INT}")
    }

    fun recovery(outcome: String) {
        if (!BuildConfig.DEBUG) return
        Log.d(TAG, "recoverListener outcome=$outcome api=${Build.VERSION.SDK_INT}")
    }

    private fun person(p: PersonFields?): String =
        if (p == null) {
            "null"
        } else {
            "{name=${name(p.name)}, key=${if (p.key == null) "null" else "<set>"}}"
        }

    /**
     * A sender name or title, logged only when it normalises to a valid `senderKey`
     * (a DLT header); anything else (a contact name, a phone number) is redacted.
     */
    private fun name(value: String?): String = when {
        value == null -> "null"
        SenderKeys.normalize(value) != null -> "\"$value\""
        else -> "<redacted len=${value.length}>"
    }
}
