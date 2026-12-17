package com.myanmar.tts.platform

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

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
    private var pendingWavResult: MethodChannel.Result? = null
    private var pendingVideoResult: MethodChannel.Result? = null
    private var pendingAudioResult: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "deviceId" -> result.success(deviceId())
            "licenseGet" -> result.success(
                mapOf(
                    "license" to prefs.getString(KEY_LICENSE, null),
                    "email" to prefs.getString(KEY_EMAIL, null),
                    "approved" to prefs.getBoolean(KEY_APPROVED, false),
                    "expiryDate" to prefs.getLong(KEY_EXPIRY, 0L).takeIf { it > 0L },
                    "trialExpires" to prefs.getLong(KEY_TRIAL, 0L).takeIf { it > 0L },
                    "paymentStatus" to prefs.getString(KEY_PAYMENT_STATUS, null),
                    "admin" to prefs.getBoolean(KEY_ADMIN, false),
                ),
            )
            "licenseSet" -> {
                val license = call.argument<String>("license")
                val email = call.argument<String>("email")
                val expiry = call.argument<Number>("expiryDate")?.toLong() ?: 0L
                val trial = call.argument<Number>("trialExpires")?.toLong() ?: 0L
                val paymentStatus = call.argument<String>("paymentStatus")
                val admin = call.argument<Boolean>("admin") ?: false
                prefs.edit()
                    .putString(KEY_LICENSE, license)
                    .putString(KEY_EMAIL, email)
                    .putBoolean(KEY_APPROVED, license != null && !license.isNullOrBlank())
                    .putLong(KEY_EXPIRY, expiry)
                    .putLong(KEY_TRIAL, trial)
                    .putString(KEY_PAYMENT_STATUS, paymentStatus)
                    .putBoolean(KEY_ADMIN, admin)
                    .apply()
                result.success(true)
            }
            "licenseClear" -> {
                // Keep language and theme preferences when the license is cleared.
                prefs.edit()
                    .remove(KEY_LICENSE)
                    .remove(KEY_EMAIL)
                    .remove(KEY_APPROVED)
                    .remove(KEY_EXPIRY)
                    .remove(KEY_TRIAL)
                    .remove(KEY_PAYMENT_STATUS)
                    .remove(KEY_ADMIN)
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
            "pickWavFile" -> pickWavFile(result)
            "pickVideoFile" -> pickVideoFile(result)
            "pickAudioFile" -> pickAudioFile(result)
            "pickImages" -> pickImages(result)
            "quotaGet" -> {
                val identity = call.argument<String>("identity") ?: ""
                result.success(prefs.getString(quotaKey(identity), null))
            }
            "quotaSet" -> {
                val identity = call.argument<String>("identity") ?: ""
                val json = call.argument<String>("json") ?: ""
                prefs.edit().putString(quotaKey(identity), json).apply()
                result.success(true)
            }
            "quotaClear" -> {
                val identity = call.argument<String>("identity") ?: ""
                prefs.edit().remove(quotaKey(identity)).apply()
                result.success(true)
            }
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

    private fun pickWavFile(result: MethodChannel.Result) {
        if (pendingWavResult != null) {
            result.error("busy", "A file picker is already open", null)
            return
        }
        pendingWavResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "audio/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("audio/mpeg", "audio/mp3", "audio/wav", "audio/x-wav", "audio/*"),
                )
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("audio/wav", "audio/x-wav", "audio/wave"),
                )
            }
            activity.startActivityForResult(intent, WAV_REQUEST_CODE)
        } catch (error: Exception) {
            pendingWavResult = null
            result.error("picker_failed", error.message, null)
        }
    }

    private fun pickAudioFile(result: MethodChannel.Result) {
        if (pendingAudioResult != null) {
            result.error("busy", "A file picker is already open", null)
            return
        }
        pendingAudioResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "audio/*"
            }
            activity.startActivityForResult(intent, AUDIO_REQUEST_CODE)
        } catch (error: Exception) {
            pendingAudioResult = null
            result.error("picker_failed", error.message, null)
        }
    }

    private fun pickVideoFile(result: MethodChannel.Result) {
        if (pendingVideoResult != null) {
            result.error("busy", "A file picker is already open", null)
            return
        }
        pendingVideoResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "video/*"
            }
            activity.startActivityForResult(intent, VIDEO_REQUEST_CODE)
        } catch (error: Exception) {
            pendingVideoResult = null
            result.error("picker_failed", error.message, null)
        }
    }

    private fun pickImages(result: MethodChannel.Result) {
        if (pendingImagesResult != null) {
            result.success(pickResult("busy", emptyList()))
            return
        }
        pendingImagesResult = result
        try {
            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }
            activity.startActivityForResult(intent, IMAGE_REQUEST_CODE)
        } catch (error: Exception) {
            pendingImagesResult = null
            result.success(pickResult("error:${error.message}", emptyList()))
        }
    }

    private fun pickResult(
        status: String,
        images: List<Map<String, Any?>>,
    ): Map<String, Any?> = mapOf("status" to status, "images" to images)

    private fun copyImages(uris: List<Uri>, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        Thread {
            val dir = File(context.filesDir, "overlay_editor/library").apply { mkdirs() }
            val copied = mutableListOf<Map<String, Any?>>()
            for (uri in uris) {
                try {
                    val name = displayName(uri) ?: "image"
                    val extension = name.substringAfterLast('.', "")
                        .takeIf { it.length in 2..5 }
                        ?: when (context.contentResolver.getType(uri)) {
                            "image/png" -> "png"
                            "image/webp" -> "webp"
                            else -> "jpg"
                        }
                    val target = File(
                        dir,
                        "img-${System.currentTimeMillis()}-${copied.size}.$extension",
                    )
                    context.contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(target).use { output ->
                            input.copyTo(output, 1 shl 20)
                        }
                    } ?: continue
                    copied.add(
                        mapOf(
                            "name" to name,
                            "path" to target.absolutePath,
                            "size" to target.length(),
                        ),
                    )
                } catch (_: Exception) {
                    // Skip an unreadable pick; the rest still import.
                }
            }
            main.post {
                if (copied.isEmpty()) {
                    result.success(pickResult("copy_failed", emptyList()))
                } else {
                    result.success(pickResult("ok", copied))
                }
            }
        }.start()
    }

    private fun quotaKey(identity: String): String =
        "quota:${identity.ifBlank { "guest" }}"

    private fun sizeOf(uri: Uri): Long {
        context.contentResolver.query(
            uri,
            arrayOf(OpenableColumns.SIZE),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (index >= 0 && !cursor.isNull(index)) return cursor.getLong(index)
            }
        }
        return -1L
    }

    /** Returns true when the result belongs to one of the app's pickers. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == IMAGE_REQUEST_CODE) {
            val result = pendingImagesResult ?: return true
            pendingImagesResult = null
            if (resultCode != Activity.RESULT_OK) {
                result.success(pickResult("canceled", emptyList()))
                return true
            }
            val uris = mutableListOf<Uri>()
            val clip = data?.clipData
            val single = data?.data
            if (clip != null) {
                for (index in 0 until clip.itemCount) {
                    clip.getItemAt(index)?.uri?.let { uris.add(it) }
                }
            } else if (single != null) {
                uris.add(single)
            }
            if (uris.isEmpty()) {
                result.success(pickResult("no_data", emptyList()))
                return true
            }
            copyImages(uris, result)
            return true
        }
        if (requestCode == WAV_REQUEST_CODE) {
            val result = pendingWavResult ?: return true
            pendingWavResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                result.success(null)
                return true
            }
            val uri = data.data!!
            try {
                val name = displayName(uri) ?: "reference.wav"
                val dir = File(context.filesDir, "clone_refs").apply { mkdirs() }
                val target = File(dir, "ref-${System.currentTimeMillis()}.wav")
                context.contentResolver.openInputStream(uri)?.use { input ->
                    target.outputStream().use { output -> input.copyTo(output) }
                } ?: throw IllegalStateException("cannot open the reference file")
                result.success(
                    mapOf(
                        "path" to target.absolutePath,
                        "name" to name,
                        "size" to target.length(),
                    ),
                )
            } catch (error: Exception) {
                result.error("read_failed", error.message, null)
            }
            return true
        }
        if (requestCode == VIDEO_REQUEST_CODE) {
            val result = pendingVideoResult ?: return true
            pendingVideoResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                result.success(null)
                return true
            }
            val uri = data.data!!
            val name = displayName(uri) ?: "video"
            val main = Handler(Looper.getMainLooper())
            Thread {
                try {
                    runCatching {
                        context.contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        )
                    }
                    val dir = File(context.filesDir, "recap_inputs").apply { mkdirs() }
                    // Keep only the most recent few inputs.
                    dir.listFiles()
                        ?.sortedByDescending { it.lastModified() }
                        ?.drop(3)
                        ?.forEach { runCatching { it.delete() } }
                    val extension = name.substringAfterLast('.', "mp4")
                        .takeIf { it.length in 2..5 } ?: "mp4"
                    val target = File(
                        dir,
                        "input-${System.currentTimeMillis()}.$extension",
                    )
                    context.contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(target).use { output ->
                            input.copyTo(output, 1 shl 20)
                        }
                    } ?: throw IllegalStateException("cannot open the video")
                    main.post {
                        result.success(
                            mapOf(
                                "name" to name,
                                "size" to target.length(),
                                "uri" to uri.toString(),
                                "path" to target.absolutePath,
                            ),
                        )
                    }
                } catch (error: Exception) {
                    // Fall back to the content URI; Media3 can often read it.
                    main.post {
                        result.success(
                            mapOf(
                                "name" to name,
                                "size" to sizeOf(uri),
                                "uri" to uri.toString(),
                            ),
                        )
                    }
                }
            }.start()
            return true
        }
        if (requestCode == AUDIO_REQUEST_CODE) {
            val result = pendingAudioResult ?: return true
            pendingAudioResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                result.success(null)
                return true
            }
            val uri = data.data!!
            val name = displayName(uri) ?: "audio"
            val main = Handler(Looper.getMainLooper())
            Thread {
                try {
                    runCatching {
                        context.contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        )
                    }
                    val dir = File(context.filesDir, "recap_audio").apply { mkdirs() }
                    val extension = name.substringAfterLast('.', "m4a")
                        .takeIf { it.length in 2..5 } ?: "m4a"
                    val target = File(dir, "audio-${System.currentTimeMillis()}.$extension")
                    context.contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(target).use { output ->
                            input.copyTo(output, 1 shl 20)
                        }
                    } ?: throw IllegalStateException("cannot open the audio")
                    main.post {
                        result.success(
                            mapOf(
                                "name" to name,
                                "size" to target.length(),
                                "uri" to uri.toString(),
                                "path" to target.absolutePath,
                            ),
                        )
                    }
                } catch (error: Exception) {
                    main.post {
                        result.success(
                            mapOf(
                                "name" to name,
                                "size" to sizeOf(uri),
                                "uri" to uri.toString(),
                            ),
                        )
                    }
                }
            }.start()
            return true
        }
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
            val bytes = context.contentResolver.openInputStream(uri)
                ?.use { it.readBytes() }
                ?: ByteArray(0)
            val content = decodeText(bytes).take(MAX_IMPORT_CHARS)
            result.success(mapOf("name" to name, "content" to content))
        } catch (error: Exception) {
            result.error("read_failed", error.message, null)
        }
        return true
    }

    /**
     * SRT files are often UTF-16 with a BOM, while .txt files are usually
     * UTF-8. Decode the BOM when present; otherwise fall back to the encoding
     * that leaves the fewest NUL characters.
     */
    private fun decodeText(bytes: ByteArray): String {
        if (bytes.size >= 2) {
            val b0 = bytes[0].toInt() and 0xFF
            val b1 = bytes[1].toInt() and 0xFF
            if (b0 == 0xFF && b1 == 0xFE) {
                return String(bytes, 2, bytes.size - 2, Charsets.UTF_16LE)
            }
            if (b0 == 0xFE && b1 == 0xFF) {
                return String(bytes, 2, bytes.size - 2, Charsets.UTF_16BE)
            }
        }
        var text = String(bytes, Charsets.UTF_8)
        if (text.contains('\u0000')) {
            val le = String(bytes, Charsets.UTF_16LE)
            val be = String(bytes, Charsets.UTF_16BE)
            text = if (le.count { it == '\u0000' } <= be.count { it == '\u0000' }) {
                le
            } else {
                be
            }
        }
        return text.removePrefix("\uFEFF")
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
        @Volatile
        var pendingImagesResult: MethodChannel.Result? = null
        const val IMAGE_REQUEST_CODE = 4405
        const val KEY_LICENSE = "license"
        const val KEY_EMAIL = "email"
        const val KEY_APPROVED = "approved"
        const val KEY_EXPIRY = "licenseExpiry"
        const val KEY_TRIAL = "licenseTrialExpires"
        const val KEY_PAYMENT_STATUS = "licensePaymentStatus"
        const val KEY_ADMIN = "licenseAdmin"
        const val KEY_LANGUAGE = "language"
        const val KEY_LIGHT_MODE = "lightMode"
        const val KEY_VOICE_ID = "voiceId"
        const val STORAGE_REQUEST_CODE = 4401
        const val FILE_REQUEST_CODE = 4402
        const val WAV_REQUEST_CODE = 4403
        const val VIDEO_REQUEST_CODE = 4404
        const val AUDIO_REQUEST_CODE = 4406
        const val MAX_IMPORT_CHARS = 200_000
    }
}
