package com.myanmar.tts.core

import kotlin.math.cos
import kotlin.math.sin

/** In-place iterative radix-2 Cooley-Tukey FFT. [n] must be a power of two. */
class Fft(private val n: Int) {

    private val cosTable = FloatArray(n / 2) { cos(2.0 * Math.PI * it / n).toFloat() }
    private val sinTable = FloatArray(n / 2) { sin(2.0 * Math.PI * it / n).toFloat() }

    fun transform(re: FloatArray, im: FloatArray) {
        require(re.size == n && im.size == n)

        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit
            if (i < j) {
                val tr = re[i]; re[i] = re[j]; re[j] = tr
                val ti = im[i]; im[i] = im[j]; im[j] = ti
            }
        }

        var size = 2
        while (size <= n) {
            val half = size / 2
            val step = n / size
            var start = 0
            while (start < n) {
                var k = 0
                for (offset in 0 until half) {
                    val a = start + offset
                    val b = a + half
                    val c = cosTable[k]
                    val s = sinTable[k]
                    val tr = re[b] * c + im[b] * s
                    val ti = -re[b] * s + im[b] * c
                    re[b] = re[a] - tr
                    im[b] = im[a] - ti
                    re[a] += tr
                    im[a] += ti
                    k += step
                }
                start += size
            }
            size = size shl 1
        }
    }
}
