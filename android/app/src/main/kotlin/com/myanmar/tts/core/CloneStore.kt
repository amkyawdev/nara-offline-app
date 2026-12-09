package com.myanmar.tts.core

import java.io.File

/** Stores clone profiles and per-voice calibration embeddings on disk. */
class CloneStore(private val root: File) {

    init {
        root.mkdirs()
    }

    fun list(): List<CloneProfile> = root.listFiles { file ->
        file.isFile && file.name.endsWith(PROFILE_SUFFIX)
    }
        ?.mapNotNull { file ->
            runCatching { CloneProfile.fromText(file.readText(Charsets.UTF_8)) }.getOrNull()
        }
        ?.sortedBy { it.createdAt }
        ?: emptyList()

    fun get(id: String): CloneProfile? = profileFile(id)
        .takeIf { it.isFile }
        ?.let { runCatching { CloneProfile.fromText(it.readText(Charsets.UTF_8)) }.getOrNull() }

    fun save(profile: CloneProfile) {
        require(profile.id.matches(ID_PATTERN)) { "invalid clone id" }
        profileFile(profile.id).writeText(profile.toText(), Charsets.UTF_8)
    }

    fun delete(id: String) {
        require(id.matches(ID_PATTERN)) { "invalid clone id" }
        profileFile(id).delete()
        File(root, "source_$id.tone").delete()
    }

    /**
     * Returns the calibration embedding for the Nara voice that will speak,
     * computing and caching it on first use.
     */
    fun sourceTone(voice: String, compute: () -> FloatArray): FloatArray {
        require(voice.matches(ID_PATTERN)) { "invalid voice id" }
        val file = File(root, "source_$voice.tone")
        if (file.isFile) {
            val cached = runCatching {
                file.readText(Charsets.UTF_8).split(',').map { it.trim().toFloat() }.toFloatArray()
            }.getOrNull()
            if (cached != null && cached.size == 256) return cached
        }
        val tone = compute()
        require(tone.size == 256) { "calibration produced ${tone.size} values" }
        file.writeText(tone.joinToString(","), Charsets.UTF_8)
        return tone
    }

    fun clearSourceTones() {
        root.listFiles { file -> file.isFile && file.name.startsWith("source_") && file.name.endsWith(".tone") }
            ?.forEach { it.delete() }
    }

    private fun profileFile(id: String): File = File(root, "$id$PROFILE_SUFFIX")

    companion object {
        const val PROFILE_SUFFIX = ".clone"
        private val ID_PATTERN = Regex("[A-Za-z0-9_-]{1,64}")

        fun newId(): String = "clone_${System.currentTimeMillis()}"
    }
}
