package com.budgetmane.app.notify

import android.app.Activity
import io.flutter.plugin.common.BinaryMessenger

/**
 * The no-op [FlavorChannels] for flavors outside Gradle's `notifyFlavors`: they have
 * no listener and register no SMS channel, so Dart's `budgetmane/sms` calls fail as
 * a missing plugin and `budgetmane/platform` reports no capture.
 */
object FlavorChannels {
    @Suppress("UNUSED_PARAMETER")
    fun register(activity: Activity, messenger: BinaryMessenger): () -> Unit = {}
}
