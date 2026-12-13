package com.myanmar.tts.zero_recap.subtitle

/** Clamps ASR cues so every subtitle has a sane, ordered duration. */
class SubtitleAligner(private val minDurationMs: Long = 300) {

    fun align(cues: List<Map<String, Any?>>): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        for (cue in cues) {
            val start = (cue["startMs"] as? Number)?.toLong() ?: continue
            val end = (cue["endMs"] as? Number)?.toLong() ?: continue
            val text = (cue["text"] as? String)?.trim().orEmpty()
            if (text.isEmpty()) continue
            out.add(
                mapOf(
                    "startMs" to start.coerceAtLeast(0),
                    "endMs" to maxOf(end, start + minDurationMs),
                    "text" to text,
                ),
            )
        }
        out.sortBy { it["startMs"] as Long }
        return out
    }
}
