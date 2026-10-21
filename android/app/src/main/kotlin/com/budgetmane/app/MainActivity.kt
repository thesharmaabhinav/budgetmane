package com.budgetmane.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import com.budgetmane.app.notify.FlavorChannels
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var timeChannel: EventChannel? = null
    private var timeHandler: TimeChangeStreamHandler? = null
    private var platformChannel: MethodChannel? = null
    private var unregisterFlavorChannels: (() -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val handler = TimeChangeStreamHandler(applicationContext)
        val channel = EventChannel(flutterEngine.dartExecutor.binaryMessenger, TIME_CHANGES)
        channel.setStreamHandler(handler)
        timeHandler = handler
        timeChannel = channel
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        platformChannel = PlatformChannel.register(messenger)
        // `budgetmane/sms` and `budgetmane/sms_events` in notify flavors, a no-op
        // elsewhere (src/notify/ vs src/noNotify/).
        unregisterFlavorChannels = FlavorChannels.register(this, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        // Dart sends no cancel when the engine goes away, so unregister the
        // receiver here instead of leaking it on applicationContext.
        timeHandler?.onCancel(null)
        timeChannel?.setStreamHandler(null)
        timeHandler = null
        timeChannel = null
        platformChannel?.setMethodCallHandler(null)
        platformChannel = null
        unregisterFlavorChannels?.invoke()
        unregisterFlavorChannels = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val TIME_CHANGES = "budgetmane/time_changes"
    }
}

/**
 * Forwards the system time, time-zone and date-change broadcasts to Dart while
 * Dart listens. These are protected system broadcasts, so no permission is
 * needed and the receiver need not be exported.
 */
private class TimeChangeStreamHandler(
    private val context: Context,
) : EventChannel.StreamHandler {
    private var receiver: BroadcastReceiver? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        unregister()
        val next = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                events.success(intent.action)
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
            addAction(Intent.ACTION_DATE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(next, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(next, filter)
        }
        receiver = next
    }

    override fun onCancel(arguments: Any?) {
        unregister()
    }

    private fun unregister() {
        receiver?.let { context.unregisterReceiver(it) }
        receiver = null
    }
}
