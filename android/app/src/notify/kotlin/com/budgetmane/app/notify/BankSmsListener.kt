package com.budgetmane.app.notify

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat

/**
 * Captures bank SMS from the default SMS app's notifications (AD-9 Listener). It runs
 * without a Flutter engine, in the app's default process, and stores raw
 * `{address, body, receivedAtMs}` only: no parsing, no `-P` filtering.
 *
 * A notification is considered only when its package is the default SMS package and
 * it is not a group summary. Everything else, and everything when there is no
 * default SMS package, is discarded unread and never logged.
 */
class BankSmsListener : NotificationListenerService() {
    override fun onCreate() {
        super.onCreate()
        DebugHooks.install(this)
        val store = NotifyRuntime.store(this)
        // Load before any post is handled: posts queue behind this on the same thread.
        NotifyRuntime.io.execute {
            try {
                store.load()
            } catch (_: Exception) {
                // A transient read failure; the next post loads again.
            }
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        NotifyRuntime.recovery.onConnected()
        NotifyRuntime.listener = this
        SpikeLog.connection(connected = true)
        connectPass()
    }

    override fun onListenerDisconnected() {
        NotifyRuntime.recovery.onDisconnected()
        if (NotifyRuntime.listener === this) NotifyRuntime.listener = null
        SpikeLog.connection(connected = false)
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        // An unbind may skip onListenerDisconnected; recovery must see it as disconnected.
        NotifyRuntime.recovery.onDisconnected()
        if (NotifyRuntime.listener === this) NotifyRuntime.listener = null
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn != null) handle(listOf(sbn))
    }

    /**
     * The Connect pass: runs what is still on screen through the same path as a post
     * (at grant time, after a rebind, and after a mirror push that adds a key).
     */
    fun connectPass() {
        val active = try {
            activeNotifications
        } catch (_: RuntimeException) {
            // Not bound (SecurityException) or the binder call failed.
            null
        } ?: return
        handle(active.toList())
    }

    private fun handle(posted: List<StatusBarNotification>) {
        val defaultPackage = NotifyRuntime.defaultSmsPackage(this) ?: return
        val fields = posted
            .filter { NotificationExtractor.fromDefaultSmsApp(it.packageName, defaultPackage) }
            .mapNotNull { sbn ->
                try {
                    toFields(sbn).also { SpikeLog.posted(sbn, it) }
                } catch (_: RuntimeException) {
                    null
                }
            }
            .filter { !it.isGroupSummary }
        if (fields.isEmpty()) return
        val store = NotifyRuntime.store(this)
        NotifyRuntime.io.execute {
            var stored = 0
            for (f in fields) {
                stored += try {
                    store.offer(f)
                } catch (_: Exception) {
                    0
                }
            }
            if (stored > 0) NotifyRuntime.tick()
        }
    }

    private fun toFields(sbn: StatusBarNotification): NotificationFields {
        val notification = sbn.notification
        val extras = notification.extras
        val style = NotificationCompat.MessagingStyle
            .extractMessagingStyleFromNotification(notification)
        return NotificationFields(
            sbnKey = sbn.key,
            isGroupSummary = notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
            whenMs = notification.`when`,
            postTimeMs = sbn.postTime,
            styleUser = style?.user?.let { PersonFields(it.name?.toString(), it.key) },
            styleMessages = style?.messages?.map { message ->
                StyleMessageFields(
                    sender = message.person?.let { PersonFields(it.name?.toString(), it.key) },
                    text = message.text?.toString(),
                    timestampMs = message.timestamp,
                )
            },
            title = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            bigText = extras?.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            text = extras?.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
        )
    }
}
