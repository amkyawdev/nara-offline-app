package com.myanmar.tts.core

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import java.io.Closeable
import java.io.File
import java.nio.FloatBuffer
import java.nio.LongBuffer
import kotlin.math.max

/**
 * OpenVoice V2 tone-color conversion, running fully on device.
 *
 * `tone_extract.onnx` turns a reference recording into a 256-d tone embedding.
 * `tone_color.onnx` applies that embedding to speech produced by Nara.
 */
class ToneColorEngine(
    extractModel: File,
    colorModel: File,
    threads: Int = 4,
) : Closeable {

    val sampleRate: Int = 22050

    private val env: OrtEnvironment = OrtEnvironment.getEnvironment()
    private val extract: OrtSession
    private val color: OrtSession

    init {
        require(extractModel.isFile) { "missing ${extractModel.name}" }
        require(colorModel.isFile) { "missing ${colorModel.name}" }
        val options = OrtSession.SessionOptions().apply {
            setIntraOpNumThreads(max(1, threads))
            setInterOpNumThreads(1)
            setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT)
            setCPUArenaAllocator(false)
        }
        extract = env.createSession(extractModel.absolutePath, options)
        color = env.createSession(colorModel.absolutePath, options)
    }

    /** Enrolls a reference recording. Returns a 256-d tone embedding. */
    @Synchronized
    fun enroll(reference: FloatArray, inputSampleRate: Int): FloatArray {
        require(reference.isNotEmpty()) { "reference is empty" }
        val audio = Resampler.resample(reference, inputSampleRate, sampleRate)
        val spec = Spectrogram.compute(audio)
        OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(spec.data),
            longArrayOf(1, spec.frames.toLong(), Spectrogram.BINS.toLong()),
        ).use { input ->
            extract.run(mapOf("input" to input)).use { result ->
                val tensor = result.get("tone_embedding").get() as OnnxTensor
                val buffer = tensor.floatBuffer
                val embedding = FloatArray(buffer.remaining())
                buffer.get(embedding)
                return embedding
            }
        }
    }

    /**
     * Converts [source] speech to the timbre of [destTone].
     *
     * @param srcTone tone embedding of the voice that produced [source]
     * @param destTone tone embedding returned by [enroll]
     * @param tau latent perturbation; 0.3 is the OpenVoice default, 0.7 is
     *            more expressive and was the best default in our tests
     */
    @Synchronized
    fun convert(
        source: FloatArray,
        sourceSampleRate: Int,
        srcTone: FloatArray,
        destTone: FloatArray,
        tau: Float = 0.7f,
    ): FloatArray {
        require(srcTone.size == 256) { "srcTone must have 256 values" }
        require(destTone.size == 256) { "destTone must have 256 values" }
        require(source.isNotEmpty()) { "source is empty" }

        val audio = Resampler.resample(source, sourceSampleRate, sampleRate)
        val spec = Spectrogram.compute(audio)
        val frequencyMajor = spec.frequencyMajor()

        val audioTensor = OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(frequencyMajor),
            longArrayOf(1, Spectrogram.BINS.toLong(), spec.frames.toLong()),
        )
        val lengthTensor = OnnxTensor.createTensor(
            env,
            LongBuffer.wrap(longArrayOf(spec.frames.toLong())),
            longArrayOf(1),
        )
        val srcTensor = OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(srcTone),
            longArrayOf(1, 256, 1),
        )
        val destTensor = OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(destTone),
            longArrayOf(1, 256, 1),
        )
        val tauTensor = OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(floatArrayOf(tau)),
            longArrayOf(1),
        )

        try {
            val feeds = mapOf(
                "audio" to audioTensor,
                "audio_length" to lengthTensor,
                "src_tone" to srcTensor,
                "dest_tone" to destTensor,
                "tau" to tauTensor,
            )
            color.run(feeds).use { result ->
                val tensor = result.get("converted_audio").get() as OnnxTensor
                val buffer = tensor.floatBuffer
                val converted = FloatArray(buffer.remaining())
                buffer.get(converted)
                return converted
            }
        } finally {
            audioTensor.close()
            lengthTensor.close()
            srcTensor.close()
            destTensor.close()
            tauTensor.close()
        }
    }

    override fun close() {
        extract.close()
        color.close()
    }
}
