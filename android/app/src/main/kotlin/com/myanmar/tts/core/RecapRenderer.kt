package com.myanmar.tts.core

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.OverlaySettings
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.Contrast
import androidx.media3.effect.HslAdjustment
import androidx.media3.effect.MatrixTransformation
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbAdjustment
import androidx.media3.effect.ScaleAndRotateTransformation
import androidx.media3.effect.StaticOverlaySettings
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
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Renders the offline recap MP4 with Media3 Transformer: cuts the selected
 * segments, burns subtitles/title/watermark, mixes the Nara narration and
 * applies the chosen colour/motion effects. No network access.
 *
 * Subtitles are drawn into a full-frame bitmap overlay so the layout, size,
 * colour and background can be controlled precisely; the bitmap is scaled by
 * the final Presentation effect, matching the Media3 demo effect order.
 */
@OptIn(UnstableApi::class)
class RecapRenderer(private val context: Context) {

    data class Segment(val startMs: Long, val endMs: Long, val text: String)

    data class MotionKeyframe(
        val time: Float,
        val scale: Float,
        val dx: Float,
        val dy: Float,
        val rotation: Float,
    )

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
        val musicPath: String? = null,
        val musicVolume: Float = 0.35f,
        val fontAsset: String?,
        val subtitlePosition: String = "bottom",
        val subtitleAlign: String = "center",
        val subtitleSize: Float = 0.052f,
        val subtitleMaxLines: Int = 2,
        val backgroundOpacity: Float = 0.55f,
        val textColor: Int = Color.WHITE,
        val titleColor: Int = Color.WHITE,
        val titleSize: Float = 0.045f,
        val backgroundColor: Int = Color.BLACK,
        val outlineColor: Int = Color.BLACK,
        val sourceWidth: Int = 0,
        val sourceHeight: Int = 0,
        val sourceHasAudio: Boolean = true,
        val muteOriginal: Boolean = false,
        val subtitleAnimation: String = "fade",
        val subtitleX: Float = -1f,
        val subtitleY: Float = -1f,
        val subtitleScale: Float = 1f,
        val titleX: Float = -1f,
        val titleY: Float = -1f,
        val titleScale: Float = 1f,
        val watermarkX: Float = -1f,
        val watermarkY: Float = -1f,
        val watermarkScale: Float = 1f,
        val motionKeyframes: List<MotionKeyframe> = emptyList(),
        val motionDurationMs: Long = 2000,
        val effectIntensity: Float = 0.7f,
        val effects: List<String>,
        val overlays: List<Map<String, Any?>> = emptyList(),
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
        val sourceW = if (request.sourceWidth > 0) request.sourceWidth else request.width
        val sourceH = if (request.sourceHeight > 0) request.sourceHeight else request.height
        val outScale = min(
            request.width.toFloat() / sourceW,
            request.height.toFloat() / sourceH,
        ).coerceAtLeast(0.01f)
        val overlayW = min(sourceW, 720).coerceAtLeast(1)
        val overlayH = (sourceH.toLong() * overlayW / sourceW).toInt().coerceAtLeast(1)
        val k = overlayW.toFloat() / sourceW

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
                .setRemoveAudio(
                    request.narrationPath != null ||
                        request.musicPath != null ||
                        request.muteOriginal,
                )
                .setEffects(
                    Effects(
                        emptyList<AudioProcessor>(),
                        buildEffects(
                            request = request,
                            segment = segment,
                            index = index,
                            font = font,
                            overlayW = overlayW,
                            overlayH = overlayH,
                            k = k,
                            outScale = outScale,
                        ),
                    ),
                )
                .build()
        }
        val sequences = mutableListOf<EditedMediaItemSequence>()
        sequences.add(
            if (request.narrationPath != null ||
                !request.sourceHasAudio ||
                request.muteOriginal
            ) {
                EditedMediaItemSequence.withVideoFrom(videoItems)
            } else {
                EditedMediaItemSequence.withAudioAndVideoFrom(videoItems)
            },
        )
        if (request.musicPath != null) {
            val music = EditedMediaItem.Builder(
                MediaItem.Builder()
                    .setUri(Uri.fromFile(File(request.musicPath)))
                    .setClippingConfiguration(
                        MediaItem.ClippingConfiguration.Builder()
                            .setEndPositionMs(totalMs)
                            .build(),
                    )
                    .build(),
            )
                .setRemoveVideo(true)
                .setEffects(
                    Effects(
                        listOf(GainAudioProcessor(request.musicVolume)),
                        emptyList(),
                    ),
                )
                .build()
            val musicSeq = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
            musicSeq.addItem(music)
            sequences.add(musicSeq.build())
        }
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
            val audio = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
            audio.addItem(narration)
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
                            failure = IOException(
                                "Media3 ${exportException.getErrorCodeName()}: " +
                                    (exportException.message ?: "export failed"),
                                exportException,
                            )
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
        overlayW: Int,
        overlayH: Int,
        k: Float,
        outScale: Float,
    ): List<Effect> {
        val effects = mutableListOf<Effect>()
        val selected = request.effects.toSet()
        val i = request.effectIntensity.coerceIn(0f, 1f)
        if (request.motionKeyframes.size >= 2) {
            effects.add(
                KeyframeTransformation(
                    keyframes = request.motionKeyframes,
                    durationUs = request.motionDurationMs.coerceAtLeast(1) * 1000,
                ),
            )
        }
        if ("film_look" in selected) {
            effects.add(
                HslAdjustment.Builder()
                    .adjustSaturation(-12f * i)
                    .adjustLightness(-4f * i)
                    .build(),
            )
            effects.add(Contrast(0.10f * i))
        }
        if ("cinematic_colours" in selected) {
            effects.add(
                HslAdjustment.Builder()
                    .adjustSaturation(18f * i)
                    .adjustHue(-6f * i)
                    .build(),
            )
            effects.add(
                RgbAdjustment.Builder()
                    .setRedScale(1f + 0.05f * i)
                    .setGreenScale(1f)
                    .setBlueScale(1f - 0.03f * i)
                    .build(),
            )
        }
        if ("grade_slider" in selected) {
            effects.add(Contrast(0.08f * i))
            effects.add(HslAdjustment.Builder().adjustSaturation(12f * i).build())
        }
        if ("day_dial" in selected) {
            effects.add(
                HslAdjustment.Builder()
                    .adjustLightness(10f * i)
                    .adjustSaturation(-8f * i)
                    .build(),
            )
        }
        if ("light_effects" in selected) {
            effects.add(
                RgbAdjustment.Builder()
                    .setRedScale(1f + 0.04f * i)
                    .setGreenScale(1f + 0.02f * i)
                    .setBlueScale(1f - 0.04f * i)
                    .build(),
            )
        }
        if ("impact_frame" in selected) {
            effects.add(Contrast(0.45f * i))
        }
        if ("kinetic_hook" in selected) {
            val scale = 1f + 0.06f * i
            effects.add(
                ScaleAndRotateTransformation.Builder()
                    .setScale(scale, scale)
                    .build(),
            )
        }
        if ("jiggle_delete" in selected) {
            val scale = 1f + 0.04f * i
            effects.add(
                ScaleAndRotateTransformation.Builder()
                    .setScale(scale, scale)
                    .build(),
            )
        }

        // Scale the video into the output frame first, then draw the overlays
        // in output coordinates so a bottom subtitle stays at the bottom even
        // when a landscape clip is letterboxed into a portrait output.
        effects.add(
            Presentation.createForWidthAndHeight(
                request.width,
                request.height,
                Presentation.LAYOUT_SCALE_TO_FIT,
            ),
        )
        val overlays = buildOverlayBitmaps(
            request = request,
            segment = segment,
            index = index,
            font = font,
            overlayW = request.width,
            overlayH = request.height,
            k = 1f,
            outScale = 1f,
        )
        if (overlays.base != null) {
            effects.add(
                OverlayEffect(
                    listOf(
                        BitmapOverlay.createStaticBitmapOverlay(
                            overlays.base,
                            fullFrameSettings(),
                        ),
                    ),
                ),
            )
        }
        if (index == 0 && overlays.intro != null) {
            effects.add(
                OverlayEffect(
                    listOf(
                        TimedBitmapOverlay(
                            bitmap = overlays.intro,
                            visibleUs = overlays.introMs * 1000,
                            base = fullFrameSettings(),
                        ),
                    ),
                ),
            )
        }
        if (overlays.subtitle != null) {
            effects.add(
                OverlayEffect(
                    listOf(
                        AnimatedBitmapOverlay(
                            bitmap = overlays.subtitle,
                            animation = request.subtitleAnimation,
                            durationUs = (segment.endMs - segment.startMs)
                                .coerceAtLeast(1) * 1000,
                            base = fullFrameSettings(),
                        ),
                    ),
                ),
            )
        }
        return effects
    }

    private fun drawImageOverlays(
        canvas: Canvas,
        overlays: List<Map<String, Any?>>,
        overlayW: Int,
        overlayH: Int,
        typeface: Typeface?,
    ) {
        val cache = HashMap<String, Bitmap?>()
        for (raw in overlays) {
            val x = overlayNum(raw["x"]) * overlayW
            val y = overlayNum(raw["y"]) * overlayH
            val w = overlayNum(raw["w"]) * overlayW
            val h = overlayNum(raw["h"]) * overlayH
            if (w <= 0f || h <= 0f) continue
            val rect = RectF(x, y, x + w, y + h)
            val alpha = (overlayNum(raw["opacity"], 1f).coerceIn(0f, 1f) * 255f).toInt()
            canvas.save()
            canvas.rotate(overlayNum(raw["rotation"]), rect.centerX(), rect.centerY())
            val layer = canvas.saveLayerAlpha(rect, alpha.coerceIn(0, 255))
            when (raw["kind"] as? String) {
                "image", "logo" ->
                    drawPictureOverlay(canvas, rect, raw, overlayW, overlayH, cache)
                else ->
                    drawTextBoxOverlay(canvas, rect, raw, overlayW, overlayH, typeface)
            }
            canvas.restoreToCount(layer)
            canvas.restore()
        }
    }

    private fun overlayNum(value: Any?, fallback: Float = 0f): Float =
        (value as? Number)?.toFloat() ?: fallback

    private fun overlayColour(value: Any?, fallback: Int): Int =
        (value as? Number)?.toInt() ?: fallback

    private fun overlayShadow(
        canvas: Canvas,
        path: Path,
        raw: Map<String, Any?>,
        overlayW: Int,
        overlayH: Int,
    ) {
        val blur = overlayNum(raw["shadowBlur"]) * overlayW
        val alpha = overlayNum(raw["shadowOpacity"])
        if (blur <= 0f || alpha <= 0f) return
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = overlayColour(raw["shadowColor"], Color.BLACK)
            this.alpha = (alpha.coerceIn(0f, 1f) * 255f).toInt()
            maskFilter = BlurMaskFilter(blur, BlurMaskFilter.Blur.NORMAL)
        }
        canvas.save()
        canvas.translate(
            overlayNum(raw["shadowDx"]) * overlayW,
            overlayNum(raw["shadowDy"]) * overlayH,
        )
        canvas.drawPath(path, paint)
        canvas.restore()
    }

    private fun overlayBorder(
        canvas: Canvas,
        path: Path,
        raw: Map<String, Any?>,
        overlayW: Int,
    ) {
        val width = overlayNum(raw["borderWidth"]) * overlayW
        if (width <= 0f) return
        canvas.drawPath(
            path,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = width
                color = overlayColour(raw["borderColor"], Color.WHITE)
            },
        )
    }

    private fun boxPath(rect: RectF, raw: Map<String, Any?>): Path {
        val radius = if (raw["template"] == "pill") {
            min(rect.width(), rect.height()) / 2f
        } else {
            overlayNum(raw["corner"]) * min(rect.width(), rect.height())
        }
        return Path().apply { addRoundRect(rect, radius, radius, Path.Direction.CW) }
    }

    private fun drawTextBoxOverlay(
        canvas: Canvas,
        rect: RectF,
        raw: Map<String, Any?>,
        overlayW: Int,
        overlayH: Int,
        typeface: Typeface?,
    ) {
        val path = boxPath(rect, raw)
        overlayShadow(canvas, path, raw, overlayW, overlayH)
        val template = raw["template"] as? String
        val outline = template == "outline"
        val neon = template == "neon"
        val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        when (template) {
            "gradient" -> fill.shader = LinearGradient(
                rect.left,
                rect.top,
                rect.right,
                rect.bottom,
                overlayColour(raw["gradientStart"], 0xFF7C4DFF.toInt()),
                overlayColour(raw["gradientEnd"], 0xFF00BFA5.toInt()),
                Shader.TileMode.CLAMP,
            )
            "glass" -> fill.shader = LinearGradient(
                rect.left,
                rect.top,
                rect.right,
                rect.bottom,
                Color.argb(110, 255, 255, 255),
                Color.argb(26, 255, 255, 255),
                Shader.TileMode.CLAMP,
            )
            else -> fill.color = overlayColour(raw["fillColor"], 0xF21B1B1B.toInt())
        }
        if (!outline) canvas.drawPath(path, fill)
        if (neon) {
            canvas.drawPath(
                path,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = overlayW * 0.014f
                    color = overlayColour(raw["borderColor"], Color.WHITE)
                    alpha = 220
                    maskFilter = BlurMaskFilter(overlayW * 0.012f, BlurMaskFilter.Blur.NORMAL)
                },
            )
        }
        if (outline || neon) {
            val width = max(overlayNum(raw["borderWidth"]) * overlayW, overlayW * 0.007f)
            canvas.drawPath(
                path,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = width
                    color = overlayColour(raw["borderColor"], Color.WHITE)
                },
            )
        } else {
            overlayBorder(canvas, path, raw, overlayW)
        }

        val text = raw["text"] as? String ?: ""
        if (text.isBlank()) return
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = overlayColour(raw["textColor"], Color.WHITE)
            textSize = overlayNum(raw["textSize"]) * overlayH
            this.typeface = typeface ?: Typeface.create(
                Typeface.DEFAULT,
                if (raw["bold"] == true) Typeface.BOLD else Typeface.NORMAL,
            )
        }
        val padding = (overlayW * 0.025f).toInt()
        val width = (rect.width().toInt() - padding * 2).coerceAtLeast(1)
        val layout = StaticLayout.Builder
            .obtain(text, 0, text.length, paint, width)
            .setAlignment(
                when (raw["align"] as? String) {
                    "left" -> Layout.Alignment.ALIGN_NORMAL
                    "right" -> Layout.Alignment.ALIGN_OPPOSITE
                    else -> Layout.Alignment.ALIGN_CENTER
                },
            )
            .setMaxLines(3)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()
        canvas.save()
        canvas.translate(
            rect.left + padding,
            rect.top + (rect.height() - layout.height) / 2f,
        )
        layout.draw(canvas)
        canvas.restore()
    }

    private fun drawPictureOverlay(
        canvas: Canvas,
        rect: RectF,
        raw: Map<String, Any?>,
        overlayW: Int,
        overlayH: Int,
        cache: MutableMap<String, Bitmap?>,
    ) {
        val path = maskPath(rect, raw)
        overlayShadow(canvas, path, raw, overlayW, overlayH)
        val bitmap = overlayBitmap(
            raw["path"] as? String ?: "",
            cache,
            overlayW.coerceAtLeast(overlayH),
        )
        if (bitmap != null) {
            canvas.save()
            canvas.clipPath(path)
            if (raw["flipH"] == true || raw["flipV"] == true) {
                canvas.translate(rect.centerX(), rect.centerY())
                canvas.scale(
                    if (raw["flipH"] == true) -1f else 1f,
                    if (raw["flipV"] == true) -1f else 1f,
                )
                canvas.translate(-rect.centerX(), -rect.centerY())
            }
            canvas.drawBitmap(
                bitmap,
                sourceRect(bitmap, rect, raw),
                rect,
                Paint(Paint.FILTER_BITMAP_FLAG),
            )
            canvas.restore()
        } else {
            canvas.drawPath(
                path,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(90, 0, 0, 0) },
            )
        }
        overlayBorder(canvas, path, raw, overlayW)
    }

    private fun maskPath(rect: RectF, raw: Map<String, Any?>): Path {
        val path = Path()
        when (raw["mask"] as? String) {
            "circle" -> path.addOval(rect, Path.Direction.CW)
            "heart" -> {
                val w = rect.width()
                val h = rect.height()
                path.moveTo(rect.centerX(), rect.bottom)
                path.cubicTo(
                    rect.left - w * 0.12f,
                    rect.top + h * 0.38f,
                    rect.left + w * 0.22f,
                    rect.top - h * 0.18f,
                    rect.centerX(),
                    rect.top + h * 0.28f,
                )
                path.cubicTo(
                    rect.right - w * 0.22f,
                    rect.top - h * 0.18f,
                    rect.right + w * 0.12f,
                    rect.top + h * 0.38f,
                    rect.centerX(),
                    rect.bottom,
                )
                path.close()
            }
            "square" -> path.addRect(rect, Path.Direction.CW)
            "hexagon" -> {
                val cx = rect.centerX()
                val cy = rect.centerY()
                val rx = rect.width() / 2f
                val ry = rect.height() / 2f
                for (index in 0 until 6) {
                    val angle = (-Math.PI / 2 + index * Math.PI / 3).toFloat()
                    val x = cx + rx * kotlin.math.cos(angle)
                    val y = cy + ry * kotlin.math.sin(angle)
                    if (index == 0) path.moveTo(x, y) else path.lineTo(x, y)
                }
                path.close()
            }
            else -> {
                val radius = overlayNum(raw["corner"]) * min(rect.width(), rect.height())
                path.addRoundRect(rect, radius, radius, Path.Direction.CW)
            }
        }
        return path
    }

    private fun sourceRect(bitmap: Bitmap, rect: RectF, raw: Map<String, Any?>): Rect {
        val imageAspect = bitmap.width.toFloat() / bitmap.height
        val boxAspect = rect.width() / rect.height()
        val cover = (raw["fit"] as? String ?: "cover") == "cover"
        val useWidth = if (cover) boxAspect > imageAspect else boxAspect < imageAspect
        var sourceW = bitmap.width.toFloat()
        var sourceH = bitmap.height.toFloat()
        if (useWidth) sourceH = sourceW / boxAspect else sourceW = sourceH * boxAspect
        val zoom = overlayNum(raw["zoom"], 1f).coerceAtLeast(0.1f)
        sourceW = min(sourceW / zoom, bitmap.width.toFloat())
        sourceH = min(sourceH / zoom, bitmap.height.toFloat())
        val left = (bitmap.width - sourceW) / 2f
        val top = (bitmap.height - sourceH) / 2f
        return Rect(
            left.toInt(),
            top.toInt(),
            (left + sourceW).toInt(),
            (top + sourceH).toInt(),
        )
    }

    private fun overlayBitmap(
        path: String,
        cache: MutableMap<String, Bitmap?>,
        target: Int,
    ): Bitmap? {
        if (path.isBlank()) return null
        if (cache.containsKey(path)) return cache[path]
        val bitmap = try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            var sample = 1
            while (bounds.outWidth / sample > target || bounds.outHeight / sample > target) {
                sample *= 2
            }
            BitmapFactory.decodeFile(
                path,
                BitmapFactory.Options().apply {
                    inSampleSize = sample
                    inPreferredConfig = Bitmap.Config.ARGB_8888
                },
            )
        } catch (_: Throwable) {
            null
        }
        cache[path] = bitmap
        return bitmap
    }

    private data class OverlayBitmaps(
        val base: Bitmap?,
        val subtitle: Bitmap?,
        val intro: Bitmap? = null,
        val introMs: Long = 0L,
    )

    /**
     * Title, watermark and visual effects live in a static base overlay; only
     * the subtitle is placed in its own bitmap so text transitions never move
     * the title or watermark.
     */
    private fun buildOverlayBitmaps(
        request: Request,
        segment: Segment,
        index: Int,
        font: Typeface?,
        overlayW: Int,
        overlayH: Int,
        k: Float,
        outScale: Float,
    ): OverlayBitmaps {
        val selected = request.effects.toSet()
        val margin = overlayW * 0.06f
        val intensity = request.effectIntensity.coerceIn(0f, 1f)

        val base = Bitmap.createBitmap(overlayW, overlayH, Bitmap.Config.ARGB_8888)
        val baseCanvas = Canvas(base)
        var baseDrawn = false
        if ("playing_grid" in selected) {
            drawGrid(baseCanvas, overlayW, overlayH, intensity)
            baseDrawn = true
        }
        if ("video_overlay" in selected) {
            drawVignette(baseCanvas, overlayW, overlayH, intensity)
            baseDrawn = true
        }
        if ("scene_transitions" in selected) {
            drawVignette(baseCanvas, overlayW, overlayH, intensity * 0.6f)
            baseDrawn = true
        }
        if ("particle_effects" in selected) {
            drawParticles(baseCanvas, overlayW, overlayH, intensity)
            baseDrawn = true
        }
        if (request.watermark.isNotBlank()) {
            drawTextBlock(
                canvas = baseCanvas,
                text = request.watermark,
                typeface = font,
                textPx = overlayTextPx(
                    request.width * 0.026f * request.watermarkScale,
                    k,
                    outScale,
                ),
                color = Color.argb(220, 255, 255, 255),
                outlineColor = Color.argb(180, 0, 0, 0),
                backgroundColor = Color.TRANSPARENT,
                backgroundOpacity = 0f,
                align = "right",
                position = "top",
                overlayW = overlayW,
                overlayH = overlayH,
                margin = margin,
                maxWidth = overlayW * 0.5f,
                maxLines = 1,
                bold = false,
                centerX = request.watermarkX.takeIf { it >= 0f },
                centerY = request.watermarkY.takeIf { it >= 0f },
            )
            baseDrawn = true
        }
        if (index == 0 && request.title.isNotBlank()) {
            drawTextBlock(
                canvas = baseCanvas,
                text = request.title,
                typeface = font,
                textPx = overlayTextPx(
                    request.width * request.titleSize * request.titleScale,
                    k,
                    outScale,
                ),
                color = request.titleColor,
                outlineColor = request.outlineColor,
                backgroundColor = request.backgroundColor,
                backgroundOpacity = 0.35f,
                align = "center",
                position = "top",
                overlayW = overlayW,
                overlayH = overlayH,
                margin = margin,
                maxWidth = overlayW * 0.9f,
                maxLines = 2,
                bold = true,
                centerX = request.titleX.takeIf { it >= 0f },
                centerY = request.titleY.takeIf { it >= 0f },
            )
            baseDrawn = true
        }
        if ("prompt_bar" in selected) {
            drawTextBlock(
                canvas = baseCanvas,
                text = "ZERO RECAP",
                typeface = font,
                textPx = overlayTextPx(request.width * 0.032f, k, outScale),
                color = request.textColor,
                outlineColor = request.outlineColor,
                backgroundColor = request.backgroundColor,
                backgroundOpacity = 0.45f,
                align = "center",
                position = "top",
                overlayW = overlayW,
                overlayH = overlayH,
                margin = margin,
                maxWidth = overlayW * 0.9f,
                maxLines = 1,
                bold = true,
            )
            baseDrawn = true
        }
        if ("comment_cta" in selected) {
            drawTextBlock(
                canvas = baseCanvas,
                text = "Follow for more recaps",
                typeface = font,
                textPx = overlayTextPx(request.width * 0.034f, k, outScale),
                color = request.textColor,
                outlineColor = request.outlineColor,
                backgroundColor = request.backgroundColor,
                backgroundOpacity = 0.45f,
                align = "center",
                position = "middle",
                overlayW = overlayW,
                overlayH = overlayH,
                margin = margin,
                maxWidth = overlayW * 0.9f,
                maxLines = 1,
                bold = true,
            )
            baseDrawn = true
        }

        val staticOverlays = request.overlays.filter {
            (it["introMs"] as? Number)?.toLong()?.let { value -> value <= 0L } ?: true
        }
        val introOverlays = request.overlays.filter {
            (it["introMs"] as? Number)?.toLong()?.let { value -> value > 0L } ?: false
        }
        if (staticOverlays.isNotEmpty()) {
            drawImageOverlays(baseCanvas, staticOverlays, overlayW, overlayH, font)
            baseDrawn = true
        }
        var introBitmap: Bitmap? = null
        var introMs = 0L
        if (introOverlays.isNotEmpty()) {
            introBitmap = Bitmap.createBitmap(overlayW, overlayH, Bitmap.Config.ARGB_8888)
            drawImageOverlays(Canvas(introBitmap), introOverlays, overlayW, overlayH, font)
            introMs = introOverlays.maxOf {
                (it["introMs"] as? Number)?.toLong() ?: 0L
            }
        }

        val subtitle = Bitmap.createBitmap(overlayW, overlayH, Bitmap.Config.ARGB_8888)
        val subtitleCanvas = Canvas(subtitle)
        var subtitleDrawn = false
        if (segment.text.isNotBlank()) {
            val giant = "giant_captions" in selected
            drawTextBlock(
                canvas = subtitleCanvas,
                text = segment.text,
                typeface = font,
                textPx = overlayTextPx(
                    request.width * request.subtitleSize *
                        (if (giant) 1.6f else 1f) * request.subtitleScale,
                    k,
                    outScale,
                ),
                color = request.textColor,
                outlineColor = request.outlineColor,
                backgroundColor = request.backgroundColor,
                backgroundOpacity = request.backgroundOpacity,
                align = request.subtitleAlign,
                position = if (giant) "middle" else request.subtitlePosition,
                overlayW = overlayW,
                overlayH = overlayH,
                margin = margin,
                maxWidth = overlayW * 0.92f,
                maxLines = request.subtitleMaxLines,
                bold = true,
                centerX = request.subtitleX.takeIf { it >= 0f },
                centerY = request.subtitleY.takeIf { it >= 0f },
            )
            subtitleDrawn = true
        }
        return OverlayBitmaps(
            base = if (baseDrawn) base else {
                base.recycle()
                null
            },
            subtitle = if (subtitleDrawn) subtitle else {
                subtitle.recycle()
                null
            },
            intro = introBitmap,
            introMs = introMs,
        )
    }

    private fun overlayTextPx(desiredOutputPx: Float, k: Float, outScale: Float): Float =
        (desiredOutputPx * k / outScale).coerceAtLeast(8f)

    private fun drawTextBlock(
        canvas: Canvas,
        text: String,
        typeface: Typeface?,
        textPx: Float,
        color: Int,
        outlineColor: Int,
        backgroundColor: Int,
        backgroundOpacity: Float,
        align: String,
        position: String,
        overlayW: Int,
        overlayH: Int,
        margin: Float,
        maxWidth: Float,
        maxLines: Int,
        bold: Boolean,
        centerX: Float? = null,
        centerY: Float? = null,
    ) {
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = typeface
            textSize = textPx
            this.color = color
            isFakeBoldText = bold
        }
        val lines = wrapText(text, fill, maxWidth, maxLines)
        if (lines.isEmpty()) return
        val lineHeight = textPx * 1.22f
        val blockWidth = lines.maxOf { fill.measureText(it) }.coerceAtMost(maxWidth)
        val blockHeight = lineHeight * lines.size
        val x: Float
        val topY: Float
        if (centerX != null && centerY != null) {
            // The live editor positions these by their centre; do not clamp,
            // otherwise the render shifts away from what the user placed.
            x = overlayW * centerX - blockWidth / 2f
            topY = overlayH * centerY - blockHeight / 2f
        } else {
            x = when (align) {
                "left" -> margin
                "right" -> (overlayW - margin - blockWidth).coerceAtLeast(margin)
                else -> ((overlayW - blockWidth) / 2f).coerceAtLeast(margin)
            }
            topY = when (position) {
                "top" -> overlayH * 0.06f
                "middle" -> (overlayH - blockHeight) / 2f
                else -> (overlayH * 0.92f - blockHeight).coerceAtLeast(overlayH * 0.4f)
            }
        }

        if (backgroundOpacity > 0f && Color.alpha(backgroundColor) > 0) {
            val padX = textPx * 0.35f
            val padY = textPx * 0.18f
            val rect = RectF(
                x - padX,
                topY - padY,
                x + blockWidth + padX,
                topY + blockHeight + padY,
            )
            val alpha = (Color.alpha(backgroundColor) * backgroundOpacity).toInt()
                .coerceIn(0, 255)
            val bg = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                this.color = Color.argb(
                    alpha,
                    Color.red(backgroundColor),
                    Color.green(backgroundColor),
                    Color.blue(backgroundColor),
                )
            }
            canvas.drawRoundRect(rect, textPx * 0.22f, textPx * 0.22f, bg)
        }

        val stroke = Paint(fill).apply {
            style = Paint.Style.STROKE
            strokeWidth = (textPx * 0.06f).coerceAtLeast(1f)
            this.color = outlineColor
        }
        val baselineOffset = -fill.fontMetrics.top
        for ((index, line) in lines.withIndex()) {
            val baseline = topY + baselineOffset + index * lineHeight
            canvas.drawText(line, x, baseline, stroke)
            canvas.drawText(line, x, baseline, fill)
        }
    }

    private fun wrapText(
        text: String,
        paint: Paint,
        maxWidth: Float,
        maxLines: Int,
    ): List<String> {
        val clean = text.replace('\n', ' ').trim()
        if (clean.isEmpty()) return emptyList()
        val lines = mutableListOf<String>()
        val current = StringBuilder()
        var lastSpace = -1
        var truncated = false
        for (ch in clean) {
            current.append(ch)
            if (ch == ' ') lastSpace = current.length - 1
            if (paint.measureText(current.toString()) > maxWidth && current.length > 1) {
                val breakAt = if (lastSpace > 0) lastSpace else current.length - 1
                val line = current.substring(0, breakAt).trim()
                if (line.isNotEmpty()) lines.add(line)
                val rest = current.substring(breakAt).trim()
                current.setLength(0)
                current.append(rest)
                lastSpace = -1
                if (lines.size >= maxLines) {
                    truncated = true
                    break
                }
            }
        }
        if (lines.size < maxLines && current.isNotEmpty()) {
            lines.add(current.toString().trim())
        } else if (current.isNotEmpty()) {
            truncated = true
        }
        if (lines.isEmpty()) return listOf(clean.take(1))
        if (truncated) {
            val last = lines[lines.lastIndex]
            lines[lines.lastIndex] = if (last.length > 1) "${last.dropLast(1)}…" else last
        }
        return lines.take(maxLines)
    }

    private fun drawGrid(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb((64 * intensity).toInt().coerceIn(0, 255), 255, 255, 255)
            strokeWidth = (width * 0.002f).coerceAtLeast(1f)
        }
        for (i in 1..2) {
            val x = width * i / 3f
            val y = height * i / 3f
            canvas.drawLine(x, 0f, x, height.toFloat(), paint)
            canvas.drawLine(0f, y, width.toFloat(), y, paint)
        }
    }

    private fun drawVignette(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                width / 2f,
                height / 2f,
                maxOf(width, height) * 0.72f,
                intArrayOf(
                    Color.TRANSPARENT,
                    Color.TRANSPARENT,
                    Color.argb((170 * intensity).toInt().coerceIn(0, 255), 0, 0, 0),
                ),
                floatArrayOf(0f, 0.55f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
    }

    private fun drawParticles(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb((70 * intensity).toInt().coerceIn(0, 255), 255, 255, 255)
        }
        val random = java.util.Random(7L)
        val radius = (width * 0.004f).coerceAtLeast(1.5f)
        repeat(90) {
            val x = random.nextFloat() * width
            val y = random.nextFloat() * height
            canvas.drawCircle(x, y, radius * (0.5f + random.nextFloat()), paint)
        }
    }

    private fun drawGlow(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                width * 0.5f,
                height * 0.38f,
                width * 0.62f,
                intArrayOf(
                    Color.argb((90 * intensity).toInt().coerceIn(0, 255), 255, 214, 170),
                    Color.argb((30 * intensity).toInt().coerceIn(0, 255), 255, 236, 210),
                    Color.TRANSPARENT,
                ),
                floatArrayOf(0f, 0.5f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
    }

    private fun drawGrain(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb((70 * intensity).toInt().coerceIn(0, 255), 255, 255, 255)
        }
        val random = java.util.Random(11L)
        repeat(900) {
            val x = random.nextFloat() * width
            val y = random.nextFloat() * height
            canvas.drawCircle(x, y, 0.8f + random.nextFloat() * 1.2f, paint)
        }
    }

    private fun drawLightLeak(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                width * 0.85f,
                height * 0.7f,
                intArrayOf(
                    Color.argb((120 * intensity).toInt().coerceIn(0, 255), 255, 160, 60),
                    Color.argb((40 * intensity).toInt().coerceIn(0, 255), 255, 80, 30),
                    Color.TRANSPARENT,
                ),
                floatArrayOf(0f, 0.45f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
    }

    private fun drawBokeh(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val random = java.util.Random(23L)
        repeat(28) {
            val radius = width * (0.012f + random.nextFloat() * 0.045f)
            val x = random.nextFloat() * width
            val y = random.nextFloat() * height
            val alpha = ((20 + random.nextFloat() * 45) * intensity).toInt().coerceIn(0, 255)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(alpha, 255, 236, 200)
                maskFilter = android.graphics.BlurMaskFilter(
                    radius * 0.35f,
                    android.graphics.BlurMaskFilter.Blur.NORMAL,
                )
            }
            canvas.drawCircle(x, y, radius, paint)
        }
    }

    private fun drawLensFlare(canvas: Canvas, width: Int, height: Int, intensity: Float) {
        val cx = width * 0.72f
        val cy = height * 0.28f
        val glow = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                cx,
                cy,
                width * 0.28f,
                intArrayOf(
                    Color.argb((140 * intensity).toInt().coerceIn(0, 255), 255, 240, 210),
                    Color.argb((40 * intensity).toInt().coerceIn(0, 255), 255, 200, 140),
                    Color.TRANSPARENT,
                ),
                floatArrayOf(0f, 0.4f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawCircle(cx, cy, width * 0.28f, glow)
        val streak = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                cx - width * 0.35f,
                cy,
                cx + width * 0.35f,
                cy,
                intArrayOf(
                    Color.TRANSPARENT,
                    Color.argb((90 * intensity).toInt().coerceIn(0, 255), 255, 245, 220),
                    Color.TRANSPARENT,
                ),
                floatArrayOf(0f, 0.5f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(
            cx - width * 0.35f,
            cy - height * 0.012f,
            cx + width * 0.35f,
            cy + height * 0.012f,
            streak,
        )
    }

    private fun fullFrameSettings(): StaticOverlaySettings =
        StaticOverlaySettings.Builder()
            .setScale(1f, 1f)
            .setBackgroundFrameAnchor(0f, 0f)
            .setOverlayFrameAnchor(0f, 0f)
            .build()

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

    /**
     * Animates the burned-in subtitle overlay. Media3 calls these methods per
     * frame, so the transform is derived from the frame timestamp. The
     * timestamp is the composition time for concatenated clips, so the
     * segment-local time is the remainder of the clip duration.
     */
    /** Shows a bitmap for the first [visibleUs] and fades it out. */
    private class TimedBitmapOverlay(
        private val bitmap: Bitmap,
        private val visibleUs: Long,
        private val base: StaticOverlaySettings,
    ) : BitmapOverlay() {

        override fun getBitmap(presentationTimeUs: Long): Bitmap = bitmap

        override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
            val fadeUs = 400_000L
            val alpha = when {
                presentationTimeUs >= visibleUs -> 0f
                presentationTimeUs >= visibleUs - fadeUs ->
                    ((visibleUs - presentationTimeUs).toFloat() / fadeUs)
                        .coerceIn(0f, 1f)
                else -> 1f
            }
            return StaticOverlaySettings.Builder()
                .setAlphaScale(alpha)
                .build()
        }
    }

    private class AnimatedBitmapOverlay(
        private val bitmap: Bitmap,
        private val animation: String,
        private val durationUs: Long,
        private val base: StaticOverlaySettings,
    ) : BitmapOverlay() {

        override fun getBitmap(presentationTimeUs: Long): Bitmap = bitmap

        override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
            if (animation == "none") return base
            // The timestamp is the composition time for concatenated clips, so
            // the segment-local time is the remainder of the clip duration.
            val local = if (durationUs <= 0L) {
                0L
            } else {
                presentationTimeUs % durationUs
            }
            val introUs = when (animation) {
                "typewriter" -> 900_000L
                "wave" -> durationUs.coerceAtLeast(1L)
                else -> 450_000L
            }
            val t = (local.toFloat() / introUs.toFloat()).coerceIn(0f, 1f)
            val eased = 1f - (1f - t) * (1f - t)
            return when (animation) {
                "fade" -> StaticOverlaySettings.Builder().setAlphaScale(t).build()
                "slide_up" -> StaticOverlaySettings.Builder()
                    .setAlphaScale(t)
                    .setOverlayFrameAnchor(0f, -0.18f * (1f - eased))
                    .build()
                "slide_left" -> StaticOverlaySettings.Builder()
                    .setAlphaScale(t)
                    .setOverlayFrameAnchor(0.18f * (1f - eased), 0f)
                    .build()
                "blur_in" -> {
                    val scale = 0.98f + 0.02f * eased
                    StaticOverlaySettings.Builder()
                        .setAlphaScale(t)
                        .setScale(scale, scale)
                        .build()
                }
                "bounce" -> {
                    val pulse = kotlin.math.sin(t * kotlin.math.PI).toFloat()
                    val scale = 0.85f + 0.15f * eased + 0.06f * pulse
                    StaticOverlaySettings.Builder()
                        .setAlphaScale(t)
                        .setScale(scale, scale)
                        .build()
                }
                "rotate" -> StaticOverlaySettings.Builder()
                    .setAlphaScale(t)
                    .setRotationDegrees(10f * (1f - eased))
                    .build()
                "zoom_out" -> {
                    val scale = 1.25f - 0.25f * eased
                    StaticOverlaySettings.Builder()
                        .setAlphaScale(t)
                        .setScale(scale, scale)
                        .build()
                }
                "karaoke" -> {
                    val scale = 0.96f + 0.04f * eased
                    StaticOverlaySettings.Builder()
                        .setAlphaScale(t)
                        .setScale(scale, scale)
                        .build()
                }
                "pop" -> {
                    val scale = 0.78f + 0.22f * eased
                    StaticOverlaySettings.Builder()
                        .setAlphaScale(t)
                        .setScale(scale, scale)
                        .build()
                }
                "wave" -> StaticOverlaySettings.Builder()
                    .setRotationDegrees(2.2f * sin(local / 250_000.0).toFloat())
                    .build()
                // A baked bitmap cannot reveal characters progressively, so the
                // renderer uses a quick fade; the live editor shows the real
                // typewriter animation.
                "typewriter" -> StaticOverlaySettings.Builder().setAlphaScale(t).build()
                else -> base
            }
        }
    }

    /**
     * Alight Motion-style camera keyframes: scale, pan and rotation are
     * interpolated per frame. The timestamp is the composition time, so the
     * clip-local time is the remainder of the motion duration.
     */
    /** Scales PCM samples by a constant gain (background music level). */
    private class GainAudioProcessor(
        private val gain: Float,
    ) : androidx.media3.common.audio.BaseAudioProcessor() {
        override fun onConfigure(
            inputAudioFormat: androidx.media3.common.audio.AudioProcessor.AudioFormat,
        ): androidx.media3.common.audio.AudioProcessor.AudioFormat = inputAudioFormat

        override fun queueInput(inputBuffer: java.nio.ByteBuffer) {
            val output = replaceOutputBuffer(inputBuffer.remaining())
            while (inputBuffer.remaining() >= 2) {
                val sample = inputBuffer.short.toInt()
                output.putShort((sample * gain).toInt().coerceIn(-32768, 32767).toShort())
            }
            output.flip()
        }
    }

    private class KeyframeTransformation(
        private val keyframes: List<MotionKeyframe>,
        private val durationUs: Long,
    ) : MatrixTransformation {

        private var width = 1
        private var height = 1

        override fun configure(inputWidth: Int, inputHeight: Int): Size {
            width = inputWidth
            height = inputHeight
            return Size(inputWidth, inputHeight)
        }

        override fun getMatrix(presentationTimeUs: Long): Matrix {
            val local = if (durationUs <= 0L) 0L else presentationTimeUs % durationUs
            val t = (local.toFloat() / durationUs.toFloat().coerceAtLeast(1f))
                .coerceIn(0f, 1f)
            val frame = interpolate(t)
            val matrix = Matrix()
            matrix.postScale(frame.scale, frame.scale, width / 2f, height / 2f)
            matrix.postRotate(frame.rotation, width / 2f, height / 2f)
            matrix.postTranslate(frame.dx * width, frame.dy * height)
            return matrix
        }

        private fun interpolate(t: Float): MotionKeyframe {
            val sorted = keyframes.sortedBy { it.time }
            if (sorted.isEmpty()) return MotionKeyframe(0f, 1f, 0f, 0f, 0f)
            if (t <= sorted.first().time) return sorted.first()
            if (t >= sorted.last().time) return sorted.last()
            for (i in 0 until sorted.size - 1) {
                val a = sorted[i]
                val b = sorted[i + 1]
                if (t in a.time..b.time) {
                    val span = (b.time - a.time).coerceAtLeast(1e-6f)
                    val f = (t - a.time) / span
                    return MotionKeyframe(
                        time = t,
                        scale = a.scale + (b.scale - a.scale) * f,
                        dx = a.dx + (b.dx - a.dx) * f,
                        dy = a.dy + (b.dy - a.dy) * f,
                        rotation = a.rotation + (b.rotation - a.rotation) * f,
                    )
                }
            }
            return sorted.last()
        }
    }
}
