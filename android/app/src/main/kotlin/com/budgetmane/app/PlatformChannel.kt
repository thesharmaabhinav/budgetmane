package com.budgetmane.app

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel `budgetmane/platform` (AD-9 Availability): `hasNotify` returns
 * `BuildConfig.HAS_NOTIFY`, generated from Gradle's `notifyFlavors`, so Dart keeps no
 * list of flavors and never infers capture from a missing plugin. `appVersion` returns
 * `{name: BuildConfig.VERSION_NAME, buildNumber: BuildConfig.BUILD_NUMBER}`, the pubspec
 * version and build number (never the per-ABI versionCode), for the About screen.
 */
internal object PlatformChannel {
    const val NAME = "budgetmane/platform"

    fun register(messenger: BinaryMessenger): MethodChannel =
        MethodChannel(messenger, NAME).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasNotify" -> result.success(BuildConfig.HAS_NOTIFY)
                    "appVersion" -> result.success(appVersionReply())
                    else -> result.notImplemented()
                }
            }
        }

    /** The `appVersion` reply that `lib/data/platform/platform_channel_client.dart` decodes. */
    internal fun appVersionReply(): Map<String, Any> = mapOf(
        "name" to BuildConfig.VERSION_NAME,
        "buildNumber" to BuildConfig.BUILD_NUMBER,
    )
}
