package com.myanmar.tts.zero_recap.asr

import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File

/** Minimal GPT-2 byte-level BPE decoder for Whisper's tokenizer.json. */
class WhisperTokenizer(tokenizerFile: File) {

    companion object {
        const val START = 50258
        const val END = 50257
        const val TRANSCRIBE = 50359
        const val NO_TIMESTAMPS = 50363
        const val FIRST_LANGUAGE = 50259
        const val LAST_LANGUAGE = 50357
    }

    private val idToToken: Array<String?>
    private val languageIds: Map<String, Int>
    private val byteDecoder: Map<Char, Byte>

    init {
        val root = JSONObject(tokenizerFile.readText())
        val added = root.optJSONArray("added_tokens")
        var maxId = 0
        val tokens = HashMap<Int, String>()
        val vocab = root.getJSONObject("model").getJSONObject("vocab")
        val keys = vocab.keys()
        while (keys.hasNext()) {
            val token = keys.next()
            val id = vocab.optInt(token, -1)
            if (id >= 0) {
                tokens[id] = token
                if (id > maxId) maxId = id
            }
        }
        val languages = HashMap<String, Int>()
        if (added != null) {
            for (index in 0 until added.length()) {
                val item = added.optJSONObject(index) ?: continue
                val id = item.optInt("id", -1)
                val content = item.optString("content")
                if (id < 0 || content.isEmpty()) continue
                tokens[id] = content
                if (id > maxId) maxId = id
                if (content.startsWith("<|") && content.endsWith("|>")) {
                    languages[content.substring(2, content.length - 2)] = id
                }
            }
        }
        idToToken = arrayOfNulls(maxId + 1)
        for ((id, token) in tokens) if (id in idToToken.indices) idToToken[id] = token
        languageIds = languages
        byteDecoder = buildByteDecoder()
    }

    fun languageToken(code: String): Int? = languageIds[code.lowercase()]

    fun decode(ids: List<Int>): String {
        val bytes = ByteArrayOutputStream()
        for (id in ids) {
            if (id == END) break
            val token = idToToken.getOrNull(id) ?: continue
            if (token.startsWith("<|") && token.endsWith("|>")) continue
            for (char in token) {
                val value = byteDecoder[char]
                if (value != null) {
                    bytes.write(value.toInt())
                } else {
                    bytes.write(char.toString().toByteArray(Charsets.UTF_8))
                }
            }
        }
        return bytes.toByteArray().toString(Charsets.UTF_8).trim()
    }

    private fun buildByteDecoder(): Map<Char, Byte> {
        val bytes = ArrayList<Int>()
        for (value in '!'.code..'~'.code) bytes.add(value)
        for (value in 0xA1..0xAC) bytes.add(value)
        for (value in 0xAE..0xFF) bytes.add(value)
        val chars = ArrayList<Int>(bytes)
        var extra = 0
        for (value in 0..255) {
            if (!bytes.contains(value)) {
                bytes.add(value)
                chars.add(256 + extra)
                extra++
            }
        }
        val map = HashMap<Char, Byte>()
        for (index in bytes.indices) {
            map[chars[index].toChar()] = bytes[index].toByte()
        }
        return map
    }
}
