package com.myanmar.tts.core

import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.security.MessageDigest

/**
 * Downloads the OpenVoice V2 tone-color graphs used for offline cloning.
 *
 * Files are pinned by size and SHA-256 so a truncated or replaced download is
 * rejected before it reaches ONNX Runtime.
 */
class CloneModelStore(
    val dir: File,
    private val repo: String = DEFAULT_REPO,
) {

    fun isReady(): Boolean = FILES.all { spec ->
        val file = File(dir, spec.name)
        file.isFile && file.length() == spec.bytes
    }

    fun ensure(onProgress: (file: String, done: Long, total: Long) -> Unit = { _, _, _ -> }) {
        dir.mkdirs()
        for (spec in FILES) {
            val target = File(dir, spec.name)
            if (target.isFile && target.length() == spec.bytes) continue
            download(spec, target, onProgress)
        }
    }

    fun delete() {
        dir.deleteRecursively()
    }

    private val base: String get() = "https://huggingface.co/$repo/resolve/main"

    private fun download(spec: FileSpec, target: File, onProgress: (String, Long, Long) -> Unit) {
        val tmp = File(target.parentFile, target.name + ".part")
        var lastError: IOException? = null
        for (attempt in 0 until 3) {
            try {
                val connection = openFollowingRedirects("$base/${spec.name}")
                if (connection.responseCode !in 200..299) {
                    throw IOException("HTTP ${connection.responseCode} for ${spec.name}")
                }
                val total = connection.contentLengthLong
                connection.inputStream.use { input ->
                    tmp.outputStream().buffered().use { output ->
                        val buffer = ByteArray(1 shl 16)
                        var done = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            done += read
                            onProgress(spec.name, done, total)
                        }
                    }
                }
                connection.disconnect()
                if (tmp.length() != spec.bytes) {
                    throw IOException("unexpected size for ${spec.name}: ${tmp.length()}")
                }
                if (sha256(tmp) != spec.sha256) {
                    throw IOException("checksum mismatch for ${spec.name}")
                }
                if (!tmp.renameTo(target)) throw IOException("cannot move ${spec.name}")
                return
            } catch (e: IOException) {
                lastError = e
                tmp.delete()
            }
        }
        throw lastError ?: IOException("download failed")
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun openFollowingRedirects(url: String): HttpURLConnection {
        val originHost = URI(url).host
        var current = URI(url)
        repeat(MAX_REDIRECTS) {
            val connection = (current.toURL().openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = 20_000
                readTimeout = 60_000
                setRequestProperty("User-Agent", "nara-android/1.0")
                if (current.host == originHost) {
                    setRequestProperty("Accept", "application/octet-stream")
                }
            }
            val code = connection.responseCode
            if (code in 300..399) {
                val location = connection.getHeaderField("Location")
                connection.disconnect()
                if (location.isNullOrBlank()) throw IOException("HTTP $code without Location")
                current = current.resolve(location)
                return@repeat
            }
            return connection
        }
        throw IOException("too many redirects")
    }

    data class FileSpec(val name: String, val bytes: Long, val sha256: String)

    companion object {
        const val DEFAULT_REPO = "Hinotsuba/OpenVoice-ONNX-v2"
        private const val MAX_REDIRECTS = 6
        val FILES = listOf(
            FileSpec(
                "tone_extract.onnx",
                3_364_792L,
                "e91c2cb696e199d2519ed8b62ca6e3c8e42cb99ca13955dd6e188051486e681c",
            ),
            FileSpec(
                "tone_color.onnx",
                157_196_170L,
                "896195b84b0cb87a828bb8cab06577e9c024356bc9727b1a8f4174154bc0affa",
            ),
        )

    }
}
