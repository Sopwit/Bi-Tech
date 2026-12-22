package com.sopwit.bitech

import android.content.Context
import android.net.Uri
import android.os.StatFs
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.file.Files
import java.nio.file.StandardCopyOption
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
    val preset: ModelPreset? = null,
)

class DownloadCancelledException : Exception("İndirme duraklatıldı. Kısmi dosya korundu; kaldığınız yerden devam edebilirsiniz.")

/**
 * Manages app-private GGUF model files with 2x free-space validation,
 * Content-Range validation on resumed downloads, cooperative pause/cancel
 * preserving valid partial files, GGUF magic header verification,
 * streaming SHA-256 verification, and strictly atomic replacement that
 * preserves the active model on any error. Mirrors iOS ModelStorage.
 */
class ModelStorage(private val context: Context) {
    private val prefs = context.getSharedPreferences("bitech_prefs", Context.MODE_PRIVATE)
    private val modelsDir = File(context.filesDir, "models")
    private val swapLock = Any()

    @Volatile
    private var downloadCancelled = false

    val activeModelFile = File(modelsDir, "active.gguf")

    fun cancelDownload() {
        downloadCancelled = true
    }

    fun getSelectedPreset(): ModelPreset {
        val saved = prefs.getString("selected_model_preset", null)
        return ModelPreset.entries.firstOrNull { it.name == saved } ?: ModelPreset.QWEN3_1_7B
    }

    fun setSelectedPreset(preset: ModelPreset) {
        prefs.edit().putString("selected_model_preset", preset.name).apply()
    }

    fun getInstalledPreset(): ModelPreset? {
        val saved = prefs.getString("installed_model_preset", null)
        ModelPreset.entries.firstOrNull { it.name == saved }?.let { return it }
        val bytes = installedBytes() ?: return null
        return ModelPreset.entries.firstOrNull { it.bytes == bytes }
    }

    private fun setInstalledPreset(preset: ModelPreset?) {
        val editor = prefs.edit()
        if (preset == null) editor.remove("installed_model_preset")
        else editor.putString("installed_model_preset", preset.name)
        editor.apply()
    }

    fun getInstalledPresetLabel(): String {
        val bytes = installedBytes() ?: return "Kurulu değil"
        val preset = getInstalledPreset()
        return if (preset != null) "Kurulu · ${preset.title}" else "Kurulu ($bytes bayt)"
    }

    fun installedBytes(): Long? = if (activeModelFile.isFile) activeModelFile.length() else null

    fun partialBytes(preset: ModelPreset): Long {
        val file = File(modelsDir, "${preset.name}.partial")
        return if (file.isFile && file.length() in 1..preset.bytes) file.length() else 0L
    }

    /**
     * Runs an inference block while preventing concurrent model swap or removal.
     */
    fun <T> withActiveModelLock(block: (File) -> T): T {
        synchronized(swapLock) {
            check(activeModelFile.isFile) { "Kurulu model dosyası bulunamadı." }
            return block(activeModelFile)
        }
    }

    fun remove() {
        LlamaBridge.abort()
        synchronized(swapLock) {
            if (activeModelFile.exists()) activeModelFile.delete()
            setInstalledPreset(null)
        }
    }

    fun downloadRecommended(onProgress: (Float) -> Unit): InstalledModel =
        download(ModelPreset.QWEN3_1_7B, onProgress)

    fun download(preset: ModelPreset, onProgress: (Float) -> Unit): InstalledModel {
        downloadCancelled = false
        if (!modelsDir.exists()) modelsDir.mkdirs()
        val partialFile = File(modelsDir, "${preset.name}.partial")
        var existingBytes = if (partialFile.isFile) partialFile.length() else 0L
        if (existingBytes > preset.bytes) {
            partialFile.delete()
            existingBytes = 0L
        }

        val stat = StatFs(modelsDir.absolutePath)
        val remaining = (preset.bytes - existingBytes).coerceAtLeast(0L)
        check(stat.availableBytes >= remaining + preset.bytes) {
            "Modeli indirmek için yeterli boş alan yok."
        }

        if (existingBytes < preset.bytes) {
            val connection = (URL(preset.downloadUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 60_000
                readTimeout = 60_000
                instanceFollowRedirects = true
                if (existingBytes > 0L) {
                    setRequestProperty("Range", "bytes=$existingBytes-")
                }
            }
            connection.connect()
            try {
                val code = connection.responseCode
                val append: Boolean
                when (code) {
                    HttpURLConnection.HTTP_PARTIAL -> {
                        val contentRange = connection.getHeaderField("Content-Range").orEmpty()
                        val expectedPrefix = "bytes $existingBytes-"
                        if (existingBytes <= 0L || !contentRange.startsWith(expectedPrefix)) {
                            partialFile.delete()
                            error("Sunucu beklenen byte aralığını döndürmedi. Yeniden deneyin.")
                        }
                        append = true
                    }
                    HttpURLConnection.HTTP_OK -> {
                        // Server ignored Range header — overwrite cleanly from byte 0.
                        existingBytes = 0L
                        append = false
                    }
                    else -> error("İndirme başarısız oldu (HTTP $code).")
                }
                onProgress((existingBytes.toFloat() / preset.bytes.toFloat()).coerceIn(0f, 1f))

                connection.inputStream.use { input ->
                    FileOutputStream(partialFile, append).use { output ->
                        val buffer = ByteArray(1 shl 20)
                        var written = existingBytes
                        while (true) {
                            if (downloadCancelled) {
                                output.fd.sync()
                                throw DownloadCancelledException()
                            }
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                            written += read
                            onProgress((written.toFloat() / preset.bytes.toFloat()).coerceIn(0f, 1f))
                        }
                        output.fd.sync()
                    }
                }
            } finally {
                connection.disconnect()
            }
        }

        if (downloadCancelled) {
            throw DownloadCancelledException()
        }

        if (partialFile.length() != preset.bytes) {
            partialFile.delete()
            error("İndirilen dosyanın boyutu beklenenden farklı. Yeniden deneyin.")
        }

        val digest = try {
            computeSha256AndValidateMagic(partialFile)
        } catch (error: Throwable) {
            partialFile.delete()
            throw error
        }
        if (digest != preset.sha256) {
            partialFile.delete()
            error("İndirilen dosya, beklenen SHA-256 değeriyle eşleşmiyor.")
        }

        activateAtomically(partialFile, preset)
        return InstalledModel(bytes = activeModelFile.length(), sha256 = digest, preset = preset)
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

            val matchedPreset = ModelPreset.entries.firstOrNull { it.sha256 == digest }
            activateAtomically(staged, matchedPreset)
            return InstalledModel(bytes = totalBytes, sha256 = digest, preset = matchedPreset)
        } finally {
            if (staged.exists()) staged.delete()
        }
    }

    /**
     * Atomically replaces active.gguf on the same filesystem without deleting
     * the previous valid model first. Aborts any active inference before swap.
     * Never falls back to a non-atomic move — preserves the previous model on error.
     */
    private fun activateAtomically(stagedFile: File, preset: ModelPreset?) {
        LlamaBridge.abort()
        synchronized(swapLock) {
            Files.move(
                stagedFile.toPath(),
                activeModelFile.toPath(),
                StandardCopyOption.ATOMIC_MOVE,
                StandardCopyOption.REPLACE_EXISTING,
            )
            setInstalledPreset(preset)
        }
    }

    /**
     * Verifies the currently installed model file against its own installed
     * preset SHA-256 (not the UI-selected preset). If no preset hash is passed
     * and the file matches a known preset, returns that preset cleanly.
     */
    fun verifyInstalledModel(expectedHash: String? = null): InstalledModel {
        require(activeModelFile.isFile) { "Kurulu model dosyası bulunamadı." }
        val digest = computeSha256AndValidateMagic(activeModelFile)
        val installedPreset = getInstalledPreset()
        val effectiveExpected = expectedHash?.trim()?.lowercase()?.takeIf { it.length == 64 }
            ?: installedPreset?.sha256
        if (effectiveExpected != null && digest != effectiveExpected) {
            error("Kurulu model dosyası beklenen SHA-256 değeriyle eşleşmiyor.")
        }
        val matchedPreset = ModelPreset.entries.firstOrNull { it.sha256 == digest }
        if (matchedPreset != null && matchedPreset != installedPreset) {
            setInstalledPreset(matchedPreset)
        }
        return InstalledModel(
            bytes = activeModelFile.length(),
            sha256 = digest,
            preset = matchedPreset ?: installedPreset,
        )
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
