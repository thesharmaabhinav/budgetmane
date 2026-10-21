package com.budgetmane.app.notify

/**
 * The reply maps of `budgetmane/sms`, as pure functions so the JVM test pins the keys
 * that `lib/data/sms/sms_channel_client.dart` decodes.
 */
object ChannelMaps {
    /** `fetchPending` → `{epoch, messages, more, dropped}`. */
    fun page(page: PendingPage): Map<String, Any> = mapOf(
        "epoch" to page.epoch,
        "messages" to page.messages.map(::message),
        "more" to page.more,
        "dropped" to page.dropped,
    )

    /** One raw message: `{id, address, body, receivedAtMs}`. */
    fun message(message: PendingMessage): Map<String, Any> = mapOf(
        "id" to message.id,
        "address" to message.address,
        "body" to message.body,
        "receivedAtMs" to message.receivedAtMs,
    )

    /** `status` → `{listenerEnabled, listenerConnected, apiLevel, lowRam, hasDefaultSmsApp}`. */
    fun status(
        listenerEnabled: Boolean,
        listenerConnected: Boolean,
        apiLevel: Int,
        lowRam: Boolean,
        hasDefaultSmsApp: Boolean,
    ): Map<String, Any> = mapOf(
        "listenerEnabled" to listenerEnabled,
        "listenerConnected" to listenerConnected,
        "apiLevel" to apiLevel,
        "lowRam" to lowRam,
        "hasDefaultSmsApp" to hasDefaultSmsApp,
    )
}
