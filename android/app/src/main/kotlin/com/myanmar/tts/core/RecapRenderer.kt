package com.myanmar.tts.core

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.text.SpannableString
import android.text.Spanned
import android.text.TextPaint
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.text.style.MetricAffectingSpan
import android.text.style.StyleSpan
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.Contrast
import androidx.media3.effect.HslAdjustment
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbAdjustment
import androidx.media3.effect.ScaleAndRotateTransformation
import androidx.media3.effect.StaticOverlaySettings
import androidx.media3.effect.TextOverlay
import androidx.media3.effect.TextureOverlay
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import java.io.File
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Renders the offline recap MP4 with Media3 Transformer: cuts the selected
 * segments, burns subtitles/title/watermark, mixes the Nara narration and
 * applies the chosen colour/motion effects. No network access.
 */
@OptIn(UnstableApi::class)
class RecapRenderer(private val context: Context) {

    data class Segment(val startMs: Long, val endMs: Long, val text: String)

    data class Request(
        val videoUri: String,
        val outputPath: String,
        val segments: List<Segment>,
        val width: Int,
        val height: Int,
        val title: String,
        val watermark: String,
        val narrationPath: String?,
        val narrationMs: Long,
        val fontAsset: String?,
        val subtitleScale: Float,
        val textColor: Int,
        val backgroundColor: Int,
        val outlineColor: Int,
        val effects: List<String>,
        val onProgress: (Int, String) -> Unit,
    )

    @Volatile
    private var cancelled = false
    private var transformer: Transformer? = null

    fun cancel() {
        cancelled = true
        Handler(Looper.getMainLooper()).post { transformer?.cancel() }
    }

    fun render(request: Request): Map<String, Any?> {
        cancelled = false
        require(request.segments.isNotEmpty()) { "no recap segments" }
        val totalMs = request.segments.sumOf { (it.endMs - it.startMs).coerceAtLeast(1) }
        val font = loadFont(request.fontAsset)
        val overlays = buildSharedOverlays(request, font)

        val videoItems = request.segments.mapIndexed { index, segment ->
            val mediaItem = MediaItem.Builder()
                .setUri(Uri.parse(request.videoUri))
                .setClippingConfiguration(
                    MediaItem.ClippingConfiguration.Builder()
                        .setStartPositionMs(segment.startMs)
                        .setEndPositionMs(segment.endMs)
                        .build(),
                )
                .build()
            EditedMediaItem.Builder(mediaItem)
                .setFrameRate(30)
                .setRemoveAudio(request.narrationPath != null)
                .setEffects(
                    Effects(
                        emptyList<AudioProcessor>(),
                        buildEffects(request, segment, index, font, overlays),
                    ),
                )
                .build()
        }
        val sequences = mutableListOf(EditedMediaItemSequence.Builder(videoItems).build())
        if (request.narrationPath != null) {
            val narration = EditedMediaItem.Builder(
                MediaItem.Builder()
                    .setUri(Uri.fromFile(File(request.narrationPath)))
                    .setClippingConfiguration(
                        MediaItem.ClippingConfiguration.Builder()
                            .setEndPositionMs(totalMs)
                            .build(),
                    )
                    .build(),
            )
                .setRemoveVideo(true)
                .build()
            val audio = EditedMediaItemSequence.Builder(narration)
            val gap = totalMs - request.narrationMs
            if (gap > 0) audio.addGap(gap * 1000)
            sequences.add(audio.build())
        }

        val composition = Composition.Builder(sequences)
            .experimentalSetForceAudioTrack(request.narrationPath != null)
            .build()

        val latch = CountDownLatch(1)
        var failure: Throwable? = null
        val handler = Handler(Looper.getMainLooper())
        handler.post {
            try {
                val built = Transformer.Builder(context)
                    .setVideoMimeType("video/avc")
                    .setAudioMimeType("audio/mp4a-latm")
                    .addListener(object : Transformer.Listener {
                        override fun onCompleted(
                            composition: Composition,
                            exportResult: ExportResult,
                        ) {
                            request.onProgress(100, "Done")
                            latch.countDown()
                        }

                        override fun onError(
                            composition: Composition,
                            exportResult: ExportResult,
                            exportException: ExportException,
                        ) {
                            failure = exportException
                            latch.countDown()
                        }
                    })
                    .build()
                transformer = built
                built.start(composition, request.outputPath)
                pollProgress(built, request.onProgress, handler, latch)
            } catch (error: Throwable) {
                failure = error
                latch.countDown()
            }
        }

        val deadline = System.currentTimeMillis() + 30 * 60 * 1000
        while (!latch.await(300, TimeUnit.MILLISECONDS)) {
            if (cancelled) {
                handler.post { transformer?.cancel() }
                throw IOException("recap cancelled")
            }
            if (System.currentTimeMillis() > deadline) {
                handler.post { transformer?.cancel() }
                throw IOException("recap render timed out")
            }
        }
        transformer = null
        failure?.let { throw it }
        if (!File(request.outputPath).isFile) throw IOException("recap output missing")
        return mapOf(
            "path" to request.outputPath,
            "durationMs" to totalMs,
            "width" to request.width,
            "height" to request.height,
        )
    }

    private fun pollProgress(
        transformer: Transformer,
        onProgress: (Int, String) -> Unit,
        handler: Handler,
        latch: CountDownLatch,
    ) {
        val holder = ProgressHolder()
        val tick = object : Runnable {
            override fun run() {
                if (cancelled || latch.count == 0L) return
                val state = transformer.getProgress(holder)
                if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                    onProgress(holder.progress.coerceIn(0, 99), "Rendering")
                }
                handler.postDelayed(this, 400)
            }
        }
        handler.postDelayed(tick, 400)
    }

    private fun buildEffects(
        request: Request,
        segment: Segment,
        index: Int,
        font: Typeface?,
        shared: List<TextureOverlay>,
    ): List<Effect> {
        val effects = mutableListOf<Effect>()
        val selected = request.effects.toSet()
        if ("film_look" in selected) {
            effects.add(HslAdjustment.Builder().adjustSaturation(-12f).adjustLightness(-4f).build())
            effects.add(Contrast(1.10f))
        }
        if ("cinematic_colours" in selected) {
            effects.add(HslAdjustment.Builder().adjustSaturation(18f).adjustHue(-6f).build())
            effects.add(
                RgbAdjustment.Builder()
                    .setRedScale(1.05f)
                    .setGreenScale(1.0f)
                    .setBlueScale(0.97f)
                    .build(),
            )
        }
        if ("grade_slider" in selected) {
            effects.add(Contrast(1.08f))
            effects.add(HslAdjustment.Builder().adjustSaturation(12f).build())
        }
        if ("day_dial" in selected) {
            effects.add(HslAdjustment.Builder().adjustLightness(10f).adjustSaturation(-8f).build())
        }
        if ("light_effects" in selected) {
            effects.add(
                RgbAdjustment.Builder()
                    .setRedScale(1.04f)
                    .setGreenScale(1.02f)
                    .setBlueScale(0.96f)
                    .build(),
            )
        }
        if ("impact_frame" in selected) {
            effects.add(Contrast(1.45f))
        }
        effects.add(
            Presentation.createForWidthAndHeight(
                request.width,
                request.height,
                Presentation.LAYOUT_SCALE_TO_FIT,
            ),
        )
        if ("kinetic_hook" in selected) {
            effects.add(ScaleAndRotateTransformation.Builder().setScale(1.06f, 1.06f).build())
        }

        val overlays = mutableListOf<TextureOverlay>()
        overlays.addAll(shared)
        if (segment.text.isNotBlank()) {
            val giant = "giant_captions" in selected
            overlays.add(
                textOverlay(
                    text = segment.text,
                    font = font,
                    sizePx = request.width * (if (giant) 0.085f else 0.052f) *
                        request.subtitleScale,
                    color = request.textColor,
                    backgroundColor = request.backgroundColor,
                    outlineColor = request.outlineColor,
                    anchorX = 0f,
                    anchorY = if (giant) -0.55f else -0.82f,
                    maxWidthPx = request.width * 0.92f,
                    bold = true,
                ),
            )
        }
        if (index == 0 && request.title.isNotBlank()) {
            overlays.add(
                textOverlay(
                    text = request.title,
                    font = font,
                    sizePx = request.width * 0.066f,
                    color = request.textColor,
                    backgroundColor = request.backgroundColor,
                    outlineColor = request.outlineColor,
                    anchorX = 0f,
                    anchorY = 0.72f,
                    maxWidthPx = request.width * 0.9f,
                    bold = true,
                ),
            )
        }
        if ("prompt_bar" in selected) {
            overlays.add(
                textOverlay(
                    text = "ZERO RECAP",
                    font = font,
                    sizePx = request.width * 0.032f,
                    color = request.textColor,
                    backgroundColor = request.backgroundColor,
                    outlineColor = request.outlineColor,
                    anchorX = 0f,
                    anchorY = 0.9f,
                    maxWidthPx = request.width * 0.9f,
                    bold = true,
                ),
            )
        }
        if ("comment_cta" in selected) {
            overlays.add(
                textOverlay(
                    text = "Follow for more recaps",
                    font = font,
                    sizePx = request.width * 0.034f,
                    color = request.textColor,
                    backgroundColor = request.backgroundColor,
                    outlineColor = request.outlineColor,
                    anchorX = 0f,
                    anchorY = -0.62f,
                    maxWidthPx = request.width * 0.9f,
                    bold = true,
                ),
            )
        }
        if (overlays.isNotEmpty()) effects.add(OverlayEffect(overlays))
        return effects
    }

    private fun buildSharedOverlays(request: Request, font: Typeface?): List<TextureOverlay> {
        val overlays = mutableListOf<TextureOverlay>()
        val selected = request.effects.toSet()
        if (request.watermark.isNotBlank()) {
            overlays.add(
                textOverlay(
                    text = request.watermark,
                    font = font,
                    sizePx = request.width * 0.026f,
                    color = Color.argb(220, 255, 255, 255),
                    backgroundColor = Color.TRANSPARENT,
                    outlineColor = Color.argb(180, 0, 0, 0),
                    anchorX = 0.82f,
                    anchorY = 0.92f,
                    maxWidthPx = request.width * 0.5f,
                    bold = false,
                ),
            )
        }
        if ("playing_grid" in selected) {
            overlays.add(
                BitmapOverlay.createStaticBitmapOverlay(
                    gridBitmap(request.width, request.height),
                    fullFrameSettings(),
                ),
            )
        }
        if ("video_overlay" in selected) {
            overlays.add(
                BitmapOverlay.createStaticBitmapOverlay(
                    vignetteBitmap(request.width, request.height),
                    fullFrameSettings(),
                ),
            )
        }
        if ("particle_effects" in selected) {
            overlays.add(
                BitmapOverlay.createStaticBitmapOverlay(
                    particleBitmap(request.width, request.height),
                    fullFrameSettings(),
                ),
            )
        }
        return overlays
    }

    private fun textOverlay(
        text: String,
        font: Typeface?,
        sizePx: Float,
        color: Int,
        backgroundColor: Int,
        outlineColor: Int,
        anchorX: Float,
        anchorY: Float,
        maxWidthPx: Float,
        bold: Boolean,
    ): TextOverlay {
        val wrapped = wrap(text, maxWidthPx, sizePx)
        val spannable = SpannableString(wrapped)
        if (font != null) spannable.setSpan(TypefaceCompat(font), 0, wrapped.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (bold) spannable.setSpan(StyleSpan(Typeface.BOLD), 0, wrapped.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        spannable.setSpan(ForegroundColorSpan(color), 0, wrapped.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (Color.alpha(backgroundColor) > 0) {
            spannable.setSpan(
                BackgroundColorSpan(backgroundColor),
                0,
                wrapped.length,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
        }
        spannable.setSpan(
            ShadowSpan(outlineColor, sizePx * 0.06f),
            0,
            wrapped.length,
            Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
        )
        val scale = (sizePx / TextOverlay.TEXT_SIZE_PIXELS).coerceAtLeast(0.05f)
        val settings = StaticOverlaySettings.Builder()
            .setScale(scale, scale)
            .setBackgroundFrameAnchor(anchorX, anchorY)
            .setOverlayFrameAnchor(0f, 0f)
            .build()
        return TextOverlay.createStaticTextOverlay(spannable, settings)
    }

    private fun fullFrameSettings(): StaticOverlaySettings =
        StaticOverlaySettings.Builder()
            .setScale(1f, 1f)
            .setBackgroundFrameAnchor(0f, 0f)
            .setOverlayFrameAnchor(0f, 0f)
            .build()

    private fun wrap(text: String, maxWidthPx: Float, sizePx: Float): String {
        val maxChars = (maxWidthPx / (sizePx * 0.56f)).toInt().coerceIn(8, 80)
        val clean = text.replace('\n', ' ').trim()
        if (clean.length <= maxChars) return clean
        val words = clean.split(' ')
        if (words.size > 1) {
            val lines = mutableListOf<String>()
            val line = StringBuilder()
            for (word in words) {
                if (line.isEmpty()) {
                    line.append(word)
                } else if (line.length + 1 + word.length <= maxChars) {
                    line.append(' ').append(word)
                } else {
                    lines.add(line.toString())
                    line.setLength(0)
                    line.append(word)
                }
                if (lines.size == 2) break
            }
            if (line.isNotEmpty() && lines.size < 2) lines.add(line.toString())
            return lines.joinToString("\n")
        }
        val first = clean.take(maxChars)
        val second = clean.drop(maxChars).take(maxChars - 1)
        return if (second.isEmpty()) first else "$first\n$second…"
    }

    private fun loadFont(asset: String?): Typeface? {
        if (asset.isNullOrBlank()) return null
        return try {
            Typeface.createFromAsset(context.assets, "flutter_assets/$asset")
        } catch (error: Exception) {
            try {
                Typeface.createFromAsset(context.assets, asset)
            } catch (error: Exception) {
                null
            }
        }
    }

    private fun gridBitmap(width: Int, height: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(64, 255, 255, 255)
            strokeWidth = (width * 0.002f).coerceAtLeast(1f)
        }
        for (i in 1..2) {
            val x = width * i / 3f
            val y = height * i / 3f
            canvas.drawLine(x, 0f, x, height.toFloat(), paint)
            canvas.drawLine(0f, y, width.toFloat(), y, paint)
        }
        return bitmap
    }

    private fun vignetteBitmap(width: Int, height: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                width / 2f,
                height / 2f,
                maxOf(width, height) * 0.72f,
                intArrayOf(Color.TRANSPARENT, Color.TRANSPARENT, Color.argb(170, 0, 0, 0)),
                floatArrayOf(0f, 0.55f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
        return bitmap
    }

    private fun particleBitmap(width: Int, height: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(70, 255, 255, 255) }
        val random = java.util.Random(7L)
        val radius = (width * 0.004f).coerceAtLeast(1.5f)
        repeat(90) {
            val x = random.nextFloat() * width
            val y = random.nextFloat() * height
            canvas.drawCircle(x, y, radius * (0.5f + random.nextFloat()), paint)
        }
        return bitmap
    }

    private class TypefaceCompat(private val typeface: Typeface) : MetricAffectingSpan() {
        override fun updateDrawState(tp: TextPaint) {
            tp.typeface = typeface
        }

        override fun updateMeasureState(tp: TextPaint) {
            tp.typeface = typeface
        }
    }

    private class ShadowSpan(private val color: Int, private val radius: Float) : MetricAffectingSpan() {
        override fun updateDrawState(tp: TextPaint) {
            tp.setShadowLayer(radius, 0f, 0f, color)
        }

        override fun updateMeasureState(tp: TextPaint) {
            tp.setShadowLayer(radius, 0f, 0f, color)
        }
    }
}
