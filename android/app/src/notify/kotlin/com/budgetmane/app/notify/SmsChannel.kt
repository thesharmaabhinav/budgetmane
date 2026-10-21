package com.budgetmane.app.notify

import android.app.Activity
import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel `budgetmane/sms` (AD-9 Kotlin channel). It hands Dart raw messages
 * only. Store work runs on [NotifyRuntime.io]; replies go back on the main thread.
 * Every failure returns a channel error, never a crash.
 */
internal class SmsChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val context: Context = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())

    private val component get() = ComponentName(context, BankSmsListener::class.java)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "fetchPending" -> background(result) {
                val page = NotifyRuntime.store(context).fetch(
                    afterId = call.long("afterId"),
                    limit = call.argument<Number>("limit")?.toInt() ?: PendingStore.MAX_PAGE,
                )
                ChannelMaps.page(page)
            }
            "ack" -> background(result) {
                val ids = call.argument<List<Number>>("ids")?.map { it.toLong() }
                    ?: throw IllegalArgumentException("ids is required")
                NotifyRuntime.store(context).ack(call.long("epoch"), ids)
                null
            }
            "ackDropped" -> background(result) {
                NotifyRuntime.store(context).ackDropped(call.long("epoch"), call.long("n"))
                null
            }
            "clearPending" -> background(result) {
                NotifyRuntime.store(context).clear()
                null
            }
            "setSenderKeys" -> background(result) {
                val keys = call.argument<List<String>>("keys")
                    ?: throw IllegalArgumentException("keys is required")
                val added = NotifyRuntime.store(context).setMirror(keys)
                if (added) main.post { NotifyRuntime.listener?.connectPass() }
                null
            }
            "recoverListener" -> foreground(result) { recoverListener() }
            "status" -> foreground(result) { status() }
            "openAccessSettings" -> foreground(result) { openAccessSettings() }
            "openAppDetails" -> foreground(result) { openAppDetails() }
            else -> result.notImplemented()
        }
    }

    private fun listenerEnabled(): Boolean = NotifyRuntime.listenerEnabled(context)

    /**
     * Disables then re-enables the listener component back to back, in one
     * synchronous method with the enable in a `finally`, so the system rebinds it.
     * Never `requestRebind`.
     */
    private fun recoverListener(): String {
        val outcome = NotifyRuntime.recovery.recover(listenerEnabled()) {
            NotifyRuntime.toggleListener(context)
        }
        SpikeLog.recovery(outcome.wire)
        return outcome.wire
    }

    private fun status(): Map<String, Any> {
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return ChannelMaps.status(
            listenerEnabled = listenerEnabled(),
            listenerConnected = NotifyRuntime.recovery.isConnected,
            apiLevel = Build.VERSION.SDK_INT,
            lowRam = activityManager.isLowRamDevice,
            hasDefaultSmsApp = NotifyRuntime.defaultSmsPackage(context) != null,
        )
    }

    /**
     * Notification-access detail page (API 30+), then the listener list, then the
     * app details page; each guarded against a missing activity.
     */
    private fun openAccessSettings(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(
                    Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                    component.flattenToString(),
                )
            if (start(detail)) return true
        }
        if (start(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))) return true
        return openAppDetails()
    }

    private fun openAppDetails(): Boolean = start(
        Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", context.packageName, null),
        ),
    )

    private fun start(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    private fun MethodCall.long(name: String): Long =
        argument<Number>(name)?.toLong() ?: throw IllegalArgumentException("$name is required")

    private fun foreground(result: MethodChannel.Result, body: () -> Any?) {
        try {
            result.success(body())
        } catch (e: Exception) {
            result.error(ERROR_CODE, e.javaClass.simpleName, e.message)
        }
    }

    private fun background(result: MethodChannel.Result, body: () -> Any?) {
        NotifyRuntime.io.execute {
            val outcome = try {
                Result.success(body())
            } catch (e: Exception) {
                Result.failure(e)
            }
            main.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error(ERROR_CODE, it.javaClass.simpleName, it.message) },
                )
            }
        }
    }

    companion object {
        const val NAME = "budgetmane/sms"
        const val EVENTS = "budgetmane/sms_events"
        const val ERROR_CODE = "sms_channel"
    }
}
