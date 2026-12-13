package com.myanmar.tts.zero_recap.subtitle

/** Writes the standard SRT block used by the export screen. */
object SrtGenerator {

    fun build(cues: List<Map<String, Any?>>): String {
        val out = StringBuilder()
        var index = 1
        for (cue in cues) {
            val start = (cue["startMs"] as? Number)?.toLong() ?: continue
            val end = (cue["endMs"] as? Number)?.toLong() ?: continue
            val text = (cue["text"] as? String)?.trim().orEmpty()
            if (text.isEmpty()) continue
            out.append(index++).append('\n')
            out.append(clock(start)).append(" --> ").append(clock(end)).append('\n')
            out.append(text).append("\n\n")
        }
        return out.toString()
    }

    private fun clock(ms: Long): String {
        val safe = ms.coerceAtLeast(0)
        val hours = safe / 3_600_000
        val minutes = (safe / 60_000) % 60
        val seconds = (safe / 1_000) % 60
        val millis = safe % 1_000
        return "%02d:%02d:%02d,%03d".format(hours, minutes, seconds, millis)
    }
}
