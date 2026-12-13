package com.myanmar.tts.core

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.security.MessageDigest
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

/**
 * Downloads the OpenVoice V2 tone-color graphs used for offline cloning.
 *
 * Large files are fetched over several parallel range requests and kept as
 * per-chunk partials, so an interrupted download resumes instead of starting
 * over. Files are pinned by size and SHA-256 and rejected before they reach
 * ONNX Runtime.
 */
class CloneModelStore(
    val dir: File,
    private val repo: String = DEFAULT_REPO,
    private val files: List<FileSpec> = FILES,
    private val baseUrls: List<String> =
        listOf("https://huggingface.co/$repo/resolve/main"),
) {

    fun isReady(): Boolean = files.all { spec ->
        val file = File(dir, spec.name)
        file.isFile && file.length() == spec.bytes
    }

    fun ensure(onProgress: (file: String, done: Long, total: Long) -> Unit = { _, _, _ -> }) {
        dir.mkdirs()
        for (spec in files) {
            val target = File(dir, spec.name)
            if (target.isFile && target.length() == spec.bytes) continue
            download(spec, target, onProgress)
        }
    }

    fun delete() {
        dir.deleteRecursively()
    }

    private fun download(spec: FileSpec, target: File, onProgress: (String, Long, Long) -> Unit) {
        var lastError: IOException? = null
        for (base in baseUrls) {
            val url = "$base/${spec.name}"
            try {
                val total = probe(url)
                if (total != null && total >= PARALLEL_THRESHOLD) {
                    try {
                        parallelDownload(spec, target, url, total, onProgress)
                        return
                    } catch (error: IOException) {
                        clearParts(target)
                    }
                }
                singleDownload(spec, target, url, onProgress)
                return
            } catch (error: IOException) {
                lastError = error
                clearParts(target)
            }
        }
        throw lastError ?: IOException("download failed for ${spec.name}")
    }

    private fun parallelDownload(
        spec: FileSpec,
        target: File,
        url: String,
        total: Long,
        onProgress: (String, Long, Long) -> Unit,
    ) {
        val chunks = if (total >= 64L * 1024 * 1024) 6 else 4
        val parts = Array(chunks) { File(target.parentFile, "${target.name}.part.$it") }
        val done = AtomicLong(0)
        for (i in 0 until chunks) {
            var length = if (parts[i].isFile) parts[i].length() else 0L
            if (length > chunkSize(total, chunks, i)) {
                parts[i].delete()
                length = 0L
            }
            done.addAndGet(length)
        }

        val pool = Executors.newFixedThreadPool(chunks)
        val errors = Collections.synchronizedList(ArrayList<Throwable>())
        val latch = CountDownLatch(chunks)
        val lastReport = AtomicLong(0)
        for (i in 0 until chunks) {
            val part = parts[i]
            val start = chunkStart(total, chunks, i)
            val end = chunkStart(total, chunks, i + 1) - 1
            pool.execute {
                try {
                    downloadRange(url, part, start, end, done, lastReport, spec.name, total, onProgress)
                } catch (error: Throwable) {
                    errors.add(error)
                } finally {
                    latch.countDown()
                }
            }
        }
        pool.shutdown()
        latch.await()
        if (errors.isNotEmpty()) {
            throw (errors.first() as? IOException) ?: IOException(errors.first())
        }

        val tmp = File(target.parentFile, target.name + ".part")
        tmp.outputStream().buffered().use { output ->
            for (part in parts) {
                part.inputStream().buffered().use { it.copyTo(output) }
            }
        }
        parts.forEach { it.delete() }
        verifyAndMove(spec, tmp, target)
        onProgress(spec.name, total, total)
    }

    private fun downloadRange(
        url: String,
        part: File,
        start: Long,
        end: Long,
        done: AtomicLong,
        lastReport: AtomicLong,
        name: String,
        total: Long,
        onProgress: (String, Long, Long) -> Unit,
    ) {
        val expected = end - start + 1
        var existing = if (part.isFile) part.length() else 0L
        if (existing > expected) {
            part.delete()
            existing = 0L
        }
        var attempts = 0
        while (existing < expected) {
            attempts++
            var connection: HttpURLConnection? = null
            try {
                connection = openFollowingRedirects(url, "bytes=${start + existing}-$end")
                if (connection.responseCode != 206) {
                    throw IOException("HTTP ${connection.responseCode} for $name")
                }
                connection.inputStream.use { input ->
                    FileOutputStream(part, true).buffered().use { output ->
                        val buffer = ByteArray(1 shl 16)
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            existing += read
                            val now = System.currentTimeMillis()
                            if (now - lastReport.get() >= 200) {
                                lastReport.set(now)
                                onProgress(name, done.addAndGet(read.toLong()), total)
                            }
                        }
                    }
                }
            } catch (error: IOException) {
                if (attempts >= 4) throw error
                Thread.sleep(400L * attempts)
            } finally {
                connection?.disconnect()
            }
        }
    }

    private fun singleDownload(
        spec: FileSpec,
        target: File,
        url: String,
        onProgress: (String, Long, Long) -> Unit,
    ) {
        val tmp = File(target.parentFile, target.name + ".part")
        var lastError: IOException? = null
        for (attempt in 0 until 3) {
            var connection: HttpURLConnection? = null
            try {
                val existing = if (tmp.isFile) tmp.length() else 0L
                connection = openFollowingRedirects(
                    url,
                    if (existing > 0) "bytes=$existing-" else null,
                )
                if (connection.responseCode !in 200..299) {
                    throw IOException("HTTP ${connection.responseCode} for ${spec.name}")
                }
                val appending = connection.responseCode == 206
                if (!appending && existing > 0) tmp.delete()
                val total = connection.contentLengthLong.let { length ->
                    if (length < 0) spec.bytes else length + if (appending) existing else 0
                }
                connection.inputStream.use { input ->
                    FileOutputStream(tmp, appending).buffered().use { output ->
                        val buffer = ByteArray(1 shl 16)
                        var written = if (appending) existing else 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            written += read
                            onProgress(spec.name, written, total)
                        }
                    }
                }
                verifyAndMove(spec, tmp, target)
                return
            } catch (error: IOException) {
                lastError = error
            } finally {
                connection?.disconnect()
            }
        }
        throw lastError ?: IOException("download failed")
    }

    private fun verifyAndMove(spec: FileSpec, tmp: File, target: File) {
        if (tmp.length() != spec.bytes) {
            tmp.delete()
            throw IOException("unexpected size for ${spec.name}: ${tmp.length()}")
        }
        if (sha256(tmp) != spec.sha256) {
            tmp.delete()
            throw IOException("checksum mismatch for ${spec.name}")
        }
        if (!tmp.renameTo(target)) throw IOException("cannot move ${spec.name}")
    }

    private fun clearParts(target: File) {
        File(target.parentFile, target.name + ".part").delete()
        for (i in 0 until 8) File(target.parentFile, "${target.name}.part.$i").delete()
    }

    private fun probe(url: String): Long? {
        var connection: HttpURLConnection? = null
        return try {
            connection = openFollowingRedirects(url, "bytes=0-0")
            if (connection.responseCode != 206) return null
            val range = connection.getHeaderField("Content-Range") ?: return null
            range.substringAfterLast('/').trim().toLongOrNull()
        } catch (error: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    private fun chunkStart(total: Long, chunks: Int, index: Int): Long =
        total * index / chunks

    private fun chunkSize(total: Long, chunks: Int, index: Int): Long =
        chunkStart(total, chunks, index + 1) - chunkStart(total, chunks, index)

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

    private fun openFollowingRedirects(url: String, range: String?): HttpURLConnection {
        val originHost = URI(url).host
        var current = URI(url)
        repeat(MAX_REDIRECTS) {
            val connection = (current.toURL().openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = 20_000
                readTimeout = 60_000
                setRequestProperty("User-Agent", "nara-android/2.0")
                if (range != null) setRequestProperty("Range", range)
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
        private const val PARALLEL_THRESHOLD = 8L * 1024 * 1024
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
