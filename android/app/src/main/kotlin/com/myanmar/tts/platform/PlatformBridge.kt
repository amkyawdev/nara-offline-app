package com.myanmar.tts.platform

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Small host bridge for things the offline engine does not cover:
 * a stable device id, the activation license, app preferences, the admin link
 * and the optional storage permission prompt.
 */
class PlatformBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {

    private val context: Context = activity
    private val prefs = context.getSharedPreferences("nara_activation", Context.MODE_PRIVATE)
    private var pendingPermissionResult: MethodChannel.Result? = null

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
                // Keep language and theme preferences when the license is cleared.
                prefs.edit()
                    .remove(KEY_LICENSE)
                    .remove(KEY_EMAIL)
                    .apply()
                result.success(true)
            }
            "settingsGet" -> result.success(
                mapOf(
                    "language" to (prefs.getString(KEY_LANGUAGE, "my") ?: "my"),
                    "lightMode" to prefs.getBoolean(KEY_LIGHT_MODE, true).toString(),
                ),
            )
            "settingsSet" -> {
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                val language = args["language"] as? String
                val lightMode = (args["lightMode"] as? String) != "false"
                prefs.edit()
                    .putString(KEY_LANGUAGE, language ?: "my")
                    .putBoolean(KEY_LIGHT_MODE, lightMode)
                    .apply()
                result.success(true)
            }
            "storagePermissionStatus" -> result.success(hasStoragePermission())
            "requestStoragePermission" -> requestStoragePermission(result)
            "openAppSettings" -> {
                try {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:${context.packageName}"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(intent)
                    result.success(true)
                } catch (error: Exception) {
                    result.error("no_handler", error.message, null)
                }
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

    /** Returns true when the result belongs to the storage permission request. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != STORAGE_REQUEST_CODE) return false
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        return true
    }

    private fun requestStoragePermission(result: MethodChannel.Result) {
        if (hasStoragePermission()) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        try {
            ActivityCompat.requestPermissions(
                activity,
                requiredStoragePermissions(),
                STORAGE_REQUEST_CODE,
            )
        } catch (error: Exception) {
            pendingPermissionResult = null
            result.error("permission_failed", error.message, null)
        }
    }

    private fun requiredStoragePermissions(): Array<String> = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
            arrayOf(Manifest.permission.READ_MEDIA_AUDIO)
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ->
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        else -> arrayOf(
            Manifest.permission.READ_EXTERNAL_STORAGE,
            Manifest.permission.WRITE_EXTERNAL_STORAGE,
        )
    }

    private fun hasStoragePermission(): Boolean = requiredStoragePermissions().all {
        ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
    }

    @Suppress("HardwareIds")
    private fun deviceId(): String =
        Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"

    private companion object {
        const val KEY_LICENSE = "license"
        const val KEY_EMAIL = "email"
        const val KEY_LANGUAGE = "language"
        const val KEY_LIGHT_MODE = "lightMode"
        const val STORAGE_REQUEST_CODE = 4401
    }
}
