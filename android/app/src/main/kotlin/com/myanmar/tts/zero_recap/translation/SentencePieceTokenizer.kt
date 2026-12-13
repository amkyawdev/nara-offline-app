package com.myanmar.tts.zero_recap.translation

import java.io.File

/** Minimal SentencePiece unigram tokenizer (ModelProto parser + Viterbi). */
class SentencePieceTokenizer(modelFile: File) {

    private data class Piece(val text: String, val score: Float, val type: Int)

    private class Node {
        val next = HashMap<Char, Node>()
        var id = -1
        var score = 0f
    }

    private val pieces = ArrayList<Piece>()
    private val root = Node()

    init {
        parsePieces(modelFile.readBytes())
        for ((id, piece) in pieces.withIndex()) {
            if (piece.type != 1 && piece.type != 4) continue
            var node = root
            for (char in piece.text) {
                node = node.next.getOrPut(char) { Node() }
            }
            node.id = id
            node.score = piece.score
        }
    }

    val size: Int get() = pieces.size
    fun pieceText(id: Int): String = pieces.getOrNull(id)?.text ?: ""
    fun pieceScore(id: Int): Float = pieces.getOrNull(id)?.score ?: 0f

    fun encode(text: String): List<Int> {
        val normalized = "▁" + text.trim().replace(' ', '▁')
        if (normalized.isEmpty()) return emptyList()
        val n = normalized.length
        val ids = ArrayList<Int>()
        var i = 0
        while (i < n) {
            var node: Node? = root
            var bestId = -1
            var bestLength = 0
            var j = i
            while (j < n) {
                node = node?.next?.get(normalized[j]) ?: break
                j++
                if (node.id >= 0) {
                    bestId = node.id
                    bestLength = j - i
                }
            }
            if (bestId >= 0) {
                ids.add(bestId)
                i += bestLength
            } else {
                ids.add(0)
                i++
            }
        }
        return ids
    }

    fun decode(ids: List<Int>): String {
        val builder = StringBuilder()
        for (id in ids) {
            if (id < 0 || id >= pieces.size) continue
            val piece = pieces[id]
            if (piece.type == 2 || piece.type == 3 || piece.type == 5) continue
            builder.append(piece.text)
        }
        return builder.toString().replace('▁', ' ').trim()
    }

    private fun parsePieces(bytes: ByteArray) {
        var position = 0
        while (position < bytes.size) {
            val tag = readVarint(bytes, position)
            position = tag.second
            val field = (tag.first ushr 3).toInt()
            val wire = (tag.first and 7L).toInt()
            if (field == 1 && wire == 2) {
                val length = readVarint(bytes, position)
                position = length.second
                val end = position + length.first.toInt()
                pieces.add(parsePiece(bytes, position, end))
                position = end
            } else {
                position = skip(bytes, position, wire)
            }
        }
    }

    private fun parsePiece(bytes: ByteArray, start: Int, end: Int): Piece {
        var position = start
        var text = ""
        var score = 0f
        var type = 1
        while (position < end) {
            val tag = readVarint(bytes, position)
            position = tag.second
            val field = (tag.first ushr 3).toInt()
            val wire = (tag.first and 7L).toInt()
            when {
                field == 1 && wire == 2 -> {
                    val length = readVarint(bytes, position)
                    position = length.second
                    val stop = position + length.first.toInt()
                    text = String(bytes, position, stop - position, Charsets.UTF_8)
                    position = stop
                }
                field == 2 && wire == 5 -> {
                    val bits = (bytes[position].toInt() and 0xFF) or
                        ((bytes[position + 1].toInt() and 0xFF) shl 8) or
                        ((bytes[position + 2].toInt() and 0xFF) shl 16) or
                        ((bytes[position + 3].toInt() and 0xFF) shl 24)
                    score = Float.fromBits(bits)
                    position += 4
                }
                field == 3 && wire == 0 -> {
                    val value = readVarint(bytes, position)
                    type = value.first.toInt()
                    position = value.second
                }
                else -> position = skip(bytes, position, wire)
            }
        }
        return Piece(text, score, type)
    }

    private fun readVarint(bytes: ByteArray, start: Int): Pair<Long, Int> {
        var value = 0L
        var shift = 0
        var position = start
        while (position < bytes.size) {
            val byte = bytes[position].toInt() and 0xFF
            position++
            value = value or ((byte and 0x7F).toLong() shl shift)
            if (byte and 0x80 == 0) break
            shift += 7
        }
        return value to position
    }

    private fun skip(bytes: ByteArray, position: Int, wire: Int): Int = when (wire) {
        0 -> readVarint(bytes, position).second
        1 -> position + 8
        2 -> {
            val length = readVarint(bytes, position)
            length.second + length.first.toInt()
        }
        5 -> position + 4
        else -> bytes.size
    }
}
