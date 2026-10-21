package com.budgetmane.app.notify

import android.app.Activity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * The one entry point `src/main/` calls for flavor channels. Flavors in Gradle's
 * `notifyFlavors` compile this copy, which registers `budgetmane/sms` and
 * `budgetmane/sms_events`; every other flavor compiles the no-op in `src/noNotify/`.
 */
object FlavorChannels {
    /** Registers the channels on [messenger]; the returned function unregisters them. */
    fun register(activity: Activity, messenger: BinaryMessenger): () -> Unit {
        DebugHooks.install(activity)
        val methods = MethodChannel(messenger, SmsChannel.NAME)
        methods.setMethodCallHandler(SmsChannel(activity))
        val events = EventChannel(messenger, SmsChannel.EVENTS)
        // The sink this registration set; cleanup clears only that one, never a newer
        // engine's.
        var ownSink: EventChannel.EventSink? = null
        fun clearOwnSink() {
            val own = ownSink ?: return
            if (NotifyRuntime.eventSink === own) NotifyRuntime.eventSink = null
            ownSink = null
        }
        events.setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    ownSink = sink
                    NotifyRuntime.eventSink = sink
                }

                override fun onCancel(arguments: Any?) {
                    clearOwnSink()
                }
            },
        )
        return {
            clearOwnSink()
            events.setStreamHandler(null)
            methods.setMethodCallHandler(null)
        }
    }
}
