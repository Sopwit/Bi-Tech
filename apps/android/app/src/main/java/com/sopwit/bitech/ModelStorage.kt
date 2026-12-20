package com.sopwit.bitech

import android.content.Context
import android.net.Uri
import android.os.StatFs
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.UUID

enum class ModelPreset(
    val title: String,
    val subtitle: String,
    val downloadUrl: String,
    val bytes: Long,
    val sha256: String,
) {
    QWEN3_1_7B(
        title = "Qwen3 1.7B Q4_K_M",
        subtitle = "Önerilen · Daha detaylı Türkçe (~1,03 GB)",
        downloadUrl = "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf",
        bytes = 1_107_409_472L,
        sha256 = "b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897",
    ),
    QWEN3_0_6B(
        title = "Qwen3 0.6B Q4_K_M",
        subtitle = "Hafif ve hızlı · Düşük depolama (~462 MB)",
        downloadUrl = "https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/resolve/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf",
        bytes = 484_220_320L,
        sha256 = "9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14",
    ),
}

data class InstalledModel(
    val bytes: Long,
    val sha256: String,
)

/**
 * Manages app-private GGUF model files with 2x free-space validation,
 * GGUF magic header verification, streaming SHA-256 verification, and
 * atomic replacement. Mirrors iOS ModelStorage.
 */
class ModelStorage(private val context: Context) {
    private val prefs = context.getSharedPreferences("bitech_prefs", Context.MODE_PRIVATE)
    private val modelsDir = File(context.filesDir, "models")
    val activeModelFile = File(modelsDir, "active.gguf")

    fun getSelectedPreset(): ModelPreset {
        val saved = prefs.getString("selected_model_preset", null)
        return ModelPreset.entries.firstOrNull { it.name == saved } ?: ModelPreset.QWEN3_1_7B
    }

    fun setSelectedPreset(preset: ModelPreset) {
        prefs.edit().putString("selected_model_preset", preset.name).apply()
    }

    fun setInstalledPreset(preset: ModelPreset?) {
        val editor = prefs.edit()
        if (preset == null) editor.remove("installed_model_preset")
        else editor.putString("installed_model_preset", preset.name)
        editor.apply()
    }

    fun getInstalledPresetLabel(): String {
        val saved = prefs.getString("installed_model_preset", null)
        ModelPreset.entries.firstOrNull { it.name == saved }?.let {
            return "Kurulu · ${it.title}"
        }
        val bytes = installedBytes() ?: return "Kurulu değil"
        return when (bytes) {
            ModelPreset.QWEN3_0_6B.bytes -> "Kurulu · ${ModelPreset.QWEN3_0_6B.title}"
            ModelPreset.QWEN3_1_7B.bytes -> "Kurulu · ${ModelPreset.QWEN3_1_7B.title}"
            else -> "Kurulu"
        }
    }

    fun installedBytes(): Long? = if (activeModelFile.isFile) activeModelFile.length() else null

    fun remove() {
        if (activeModelFile.exists()) activeModelFile.delete()
        setInstalledPreset(null)
    }

    fun downloadRecommended(onProgress: (Float) -> Unit): InstalledModel =
        download(ModelPreset.QWEN3_1_7B, onProgress)

    fun download(preset: ModelPreset, onProgress: (Float) -> Unit): InstalledModel {
        if (!modelsDir.exists()) modelsDir.mkdirs()
        val stat = StatFs(modelsDir.absolutePath)
        check(stat.availableBytes >= preset.bytes * 2) {
            "Modeli indirmek için yeterli boş alan yok (en az 2× dosya boyutu gerekir)."
        }

        val staged = File(modelsDir, "${UUID.randomUUID()}.tmp")
        try {
            val connection = (URL(preset.downloadUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 60_000
                readTimeout = 60_000
                instanceFollowRedirects = true
            }
            connection.connect()
            check(connection.responseCode in 200..299) {
                "İndirme başarısız oldu (HTTP ${connection.responseCode})."
            }

            val totalExpected = connection.contentLengthLong.takeIf { it > 0 } ?: preset.bytes
            val md = MessageDigest.getInstance("SHA-256")
            var written = 0L

            connection.inputStream.use { input ->
                val header = ByteArray(4)
                check(input.read(header) == 4 && String(header, Charsets.UTF_8) == "GGUF") {
                    "İndirilen dosya geçerli bir GGUF değil."
                }
                md.update(header)
                written += 4
                FileOutputStream(staged).use { output ->
                    output.write(header)
                    val buffer = ByteArray(1 shl 20)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        md.update(buffer, 0, read)
                        output.write(buffer, 0, read)
                        written += read
                        onProgress((written.toFloat() / totalExpected.toFloat()).coerceIn(0f, 1f))
                    }
                    output.fd.sync()
                }
            }
            val digest = md.digest().joinToString("") { "%02x".format(it) }
            check(digest == preset.sha256) {
                "İndirilen dosya, beklenen SHA-256 değeriyle eşleşmiyor."
            }
            if (activeModelFile.exists()) activeModelFile.delete()
            check(staged.renameTo(activeModelFile)) { "Model dosyası etkinleştirilemedi." }
            setInstalledPreset(preset)
            return InstalledModel(bytes = written, sha256 = digest)
        } finally {
            if (staged.exists()) staged.delete()
        }
    }

    fun install(sourceUri: Uri, expectedHash: String): InstalledModel {
        val expected = expectedHash.trim().lowercase()
        require(expected.length == 64 && expected.all { it in '0'..'9' || it in 'a'..'f' }) {
            "Kaynağınızın 64 karakterli SHA-256 değerini girin."
        }
        if (!modelsDir.exists()) modelsDir.mkdirs()

        val descriptor = context.contentResolver.openAssetFileDescriptor(sourceUri, "r")
            ?: error("Seçilen dosya açılamadı.")
        val fileSize = descriptor.length
        descriptor.close()

        val stat = StatFs(modelsDir.absolutePath)
        if (fileSize > 0 && stat.availableBytes < fileSize * 2) {
            error("Modeli aktarmak için yeterli boş alan yok (en az 2× dosya boyutu gerekir).")
        }

        val staged = File(modelsDir, "${UUID.randomUUID()}.tmp")
        try {
            val md = MessageDigest.getInstance("SHA-256")
            var totalBytes = 0L
            context.contentResolver.openInputStream(sourceUri)?.use { input ->
                val header = ByteArray(4)
                check(input.read(header) == 4 && String(header, Charsets.UTF_8) == "GGUF") {
                    "Geçerli bir GGUF dosyası seçin."
                }
                md.update(header)
                totalBytes += 4
                FileOutputStream(staged).use { output ->
                    output.write(header)
                    val buffer = ByteArray(1 shl 20)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        md.update(buffer, 0, read)
                        output.write(buffer, 0, read)
                        totalBytes += read
                    }
                    output.fd.sync()
                }
            } ?: error("Dosya okunamadı.")

            val digest = md.digest().joinToString("") { "%02x".format(it) }
            check(digest == expected) {
                "Dosya, beklenen SHA-256 değeriyle eşleşmiyor."
            }

            if (activeModelFile.exists()) {
                activeModelFile.delete()
            }
            check(staged.renameTo(activeModelFile)) {
                "Model dosyası etkinleştirilemedi."
            }
            return InstalledModel(bytes = totalBytes, sha256 = digest)
        } finally {
            if (staged.exists()) staged.delete()
        }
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
        const val RECOMMENDED_URL =
            "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf"
        const val RECOMMENDED_SHA256 =
            "b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897"
        const val RECOMMENDED_BYTES = 1_107_409_472L
    }
}
