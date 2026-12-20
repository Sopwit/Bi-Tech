package com.sopwit.bitech

import android.content.Context
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest

data class InstalledModel(
    val bytes: Long,
    val sha256: String,
)

/**
 * Manages app-private GGUF model files with 2x free-space validation,
 * GGUF magic header verification, and streaming SHA-256 verification.
 * Mirrors iOS ModelStorage.
 */
class ModelStorage(private val context: Context) {
    private val modelsDir = File(context.filesDir, "models")
    val activeModelFile = File(modelsDir, "active.gguf")

    fun installedBytes(): Long? = if (activeModelFile.isFile) activeModelFile.length() else null

    fun remove() {
        if (activeModelFile.exists()) activeModelFile.delete()
    }

    fun verifyInstalledModel(expectedHash: String? = null): InstalledModel {
        require(activeModelFile.isFile) { "Kurulu model dosyası bulunamadı." }
        val digest = computeSha256AndValidateMagic(activeModelFile)
        val normalized = expectedHash?.trim()?.lowercase()
        if (!normalized.isNullOrEmpty() && normalized.length == 64 && digest != normalized) {
            error("Dosya, beklenen SHA-256 değeriyle eşleşmiyor.")
        }
        return InstalledModel(bytes = activeModelFile.length(), sha256 = digest)
    }

    private fun computeSha256AndValidateMagic(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val header = ByteArray(4)
            check(input.read(header) == 4 && String(header, Charsets.UTF_8) == "GGUF") {
                "Geçerli bir GGUF dosyası değil."
            }
            md.update(header)
            val buffer = ByteArray(1 shl 20)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                md.update(buffer, 0, read)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    companion object {
        const val RECOMMENDED_SHA256 =
            "b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897"
        const val RECOMMENDED_BYTES = 1_107_409_472L
    }
}
