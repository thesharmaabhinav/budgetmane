package com.budgetmane.app

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel `budgetmane/platform` (AD-9 Availability): `hasNotify` returns
 * `BuildConfig.HAS_NOTIFY`, generated from Gradle's `notifyFlavors`, so Dart keeps no
 * list of flavors and never infers capture from a missing plugin.
 */
internal object PlatformChannel {
    const val NAME = "budgetmane/platform"

    fun register(messenger: BinaryMessenger): MethodChannel =
        MethodChannel(messenger, NAME).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasNotify" -> result.success(BuildConfig.HAS_NOTIFY)
                    else -> result.notImplemented()
                }
            }
        }
}
