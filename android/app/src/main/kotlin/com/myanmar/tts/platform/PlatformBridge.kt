package com.myanmar.tts.platform

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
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
    private var pendingFileResult: MethodChannel.Result? = null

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
            "voiceGet" -> result.success(prefs.getString(KEY_VOICE_ID, null))
            "voiceSet" -> {
                prefs.edit()
                    .putString(KEY_VOICE_ID, call.argument<String>("voiceId"))
                    .apply()
                result.success(true)
            }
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
            "pickTextFile" -> pickTextFile(result)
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

    private fun pickTextFile(result: MethodChannel.Result) {
        if (pendingFileResult != null) {
            result.error("busy", "A file picker is already open", null)
            return
        }
        pendingFileResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "text/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf(
                        "text/plain",
                        "application/x-subrip",
                        "application/srt",
                        "text/srt",
                        "application/octet-stream",
                    ),
                )
            }
            activity.startActivityForResult(intent, FILE_REQUEST_CODE)
        } catch (error: Exception) {
            pendingFileResult = null
            result.error("picker_failed", error.message, null)
        }
    }

    /** Returns true when the result belongs to the SRT/TXT picker. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != FILE_REQUEST_CODE) return false
        val result = pendingFileResult ?: return true
        pendingFileResult = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null)
            return true
        }
        val uri = data.data!!
        try {
            val name = displayName(uri) ?: "import.txt"
            val content = context.contentResolver.openInputStream(uri)?.use { stream ->
                stream.bufferedReader(Charsets.UTF_8).use { reader ->
                    val builder = StringBuilder()
                    val buffer = CharArray(8192)
                    while (builder.length < MAX_IMPORT_CHARS) {
                        val read = reader.read(buffer)
                        if (read <= 0) break
                        val take = minOf(read, MAX_IMPORT_CHARS - builder.length)
                        builder.append(buffer, 0, take)
                    }
                    builder.toString()
                }
            } ?: ""
            result.success(mapOf("name" to name, "content" to content))
        } catch (error: Exception) {
            result.error("read_failed", error.message, null)
        }
        return true
    }

    private fun displayName(uri: Uri): String? {
        context.contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) return cursor.getString(index)
            }
        }
        return uri.lastPathSegment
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
        const val KEY_VOICE_ID = "voiceId"
        const val STORAGE_REQUEST_CODE = 4401
        const val FILE_REQUEST_CODE = 4402
        const val MAX_IMPORT_CHARS = 200_000
    }
}
