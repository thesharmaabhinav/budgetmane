package com.budgetmane.app.notify

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.provider.Telephony
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Process-wide capture state shared by [BankSmsListener] and [SmsChannel], which both
 * run in the app's default process: the one [PendingStore], the `connected` flag and
 * recovery guard, the cached default SMS package, the `sms_events` sink, and the one
 * background thread that touches the store file.
 */
internal object NotifyRuntime {
    @Volatile private var storeInstance: PendingStore? = null
    @Volatile private var defaultSms: CachedValue<String?>? = null

    /** Store I/O runs here, one task at a time, never on the main thread. */
    val io: ExecutorService = Executors.newSingleThreadExecutor()

    private val main = Handler(Looper.getMainLooper())

    val recovery = ListenerRecovery(
        nowMs = { SystemClock.elapsedRealtime() },
        processStartMs = Process.getStartElapsedRealtime(),
    )

    /** The connected listener, for the Connect re-run after a mirror push. */
    @Volatile var listener: BankSmsListener? = null

    /** Set while Dart listens on `budgetmane/sms_events`; used on the main thread. */
    var eventSink: EventChannel.EventSink? = null

    fun store(context: Context): PendingStore =
        storeInstance ?: synchronized(this) {
            storeInstance ?: PendingStore(
                File(context.applicationContext.noBackupFilesDir, PendingStore.FILE_NAME),
            ).also { storeInstance = it }
        }

    /**
     * `Telephony.Sms.getDefaultSmsPackage()`, refreshed at most once a minute. On API
     * 30+ it needs the `SENDTO smsto` `<queries>` entry in the notify manifest.
     */
    fun defaultSmsPackage(context: Context): String? {
        val cache = defaultSms ?: synchronized(this) {
            defaultSms ?: CachedValue<String?>(
                ttlMs = 60_000L,
                nowMs = { SystemClock.elapsedRealtime() },
                load = { Telephony.Sms.getDefaultSmsPackage(context.applicationContext) },
            ).also { defaultSms = it }
        }
        return cache.get()
    }

    /** Notification access is granted to this app. */
    fun listenerEnabled(context: Context): Boolean =
        NotificationManagerCompat.getEnabledListenerPackages(context)
            .contains(context.packageName)

    /**
     * Disables then re-enables the listener component back to back, with the enable in
     * a `finally`, so the system rebinds it (AD-9 Recovery). Never `requestRebind`.
     * [gapMs] > 0 waits between the two, which only the debug spike trigger uses.
     */
    fun toggleListener(context: Context, gapMs: Long = 0L) {
        val pm = context.packageManager
        val component = ComponentName(context, BankSmsListener::class.java)
        try {
            pm.setComponentEnabledSetting(
                component,
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
            if (gapMs > 0) Thread.sleep(gapMs)
        } finally {
            pm.setComponentEnabledSetting(
                component,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    /** Emits one tick on `budgetmane/sms_events` if an engine is listening. */
    fun tick() {
        main.post { eventSink?.success(null) }
    }
}
