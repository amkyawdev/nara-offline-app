package com.myanmar.tts.core

/** A saved clone profile: a 256-d tone embedding plus display metadata. */
data class CloneProfile(
    val id: String,
    val name: String,
    val embedding: FloatArray,
    val createdAt: String,
    val referencePath: String? = null,
) {

    init {
        require(embedding.size == 256) { "embedding must have 256 values" }
    }

    fun toText(): String = buildString {
        appendLine("version=1")
        appendLine("id=$id")
        appendLine("name=${name.replace('\n', ' ')}")
        appendLine("created_at=$createdAt")
        appendLine("reference=${referencePath ?: ""}")
        appendLine("embedding=${embedding.joinToString(",")}")
    }

    companion object {
        fun fromText(text: String): CloneProfile? {
            val values = HashMap<String, String>()
            for (line in text.lineSequence()) {
                val index = line.indexOf('=')
                if (index <= 0) continue
                values[line.substring(0, index)] = line.substring(index + 1)
            }
            if (values["version"] != "1") return null
            val id = values["id"] ?: return null
            val name = values["name"] ?: id
            val embedding = values["embedding"]
                ?.split(',')
                ?.mapNotNull { it.trim().toFloatOrNull() }
                ?.toFloatArray()
                ?: return null
            if (embedding.size != 256) return null
            return CloneProfile(
                id = id,
                name = name,
                embedding = embedding,
                createdAt = values["created_at"] ?: "",
                referencePath = values["reference"]?.takeIf { it.isNotBlank() },
            )
        }
    }
}
