package com.myanmar.tts.platform

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Small host bridge for things the offline engine does not cover:
 * a stable device id, the stored activation license and opening the admin link.
 */
class PlatformBridge(private val context: Context) : MethodChannel.MethodCallHandler {

    private val prefs = context.getSharedPreferences("nara_activation", Context.MODE_PRIVATE)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "deviceId" -> result.success(deviceId())
            "licenseGet" -> result.success(
                mapOf(
                    "license" to prefs.getString(KEY_LICENSE, null),
                    "email" to prefs.getString(KEY_EMAIL, null),
                ),
            )
            "licenseSet" -> {
                val license = call.argument<String>("license")
                val email = call.argument<String>("email")
                prefs.edit()
                    .putString(KEY_LICENSE, license)
                    .putString(KEY_EMAIL, email)
                    .apply()
                result.success(true)
            }
            "licenseClear" -> {
                prefs.edit().clear().apply()
                result.success(true)
            }
            "openUrl" -> {
                val url = call.argument<String>("url")
                if (url.isNullOrBlank()) {
                    result.error("bad_args", "url is required", null)
                } else {
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        context.startActivity(intent)
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("no_handler", error.message, null)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("HardwareIds")
    private fun deviceId(): String =
        Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"

    private companion object {
        const val KEY_LICENSE = "license"
        const val KEY_EMAIL = "email"
    }
}
