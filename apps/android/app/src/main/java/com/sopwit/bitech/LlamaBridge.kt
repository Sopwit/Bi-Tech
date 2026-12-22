package com.sopwit.bitech

/**
 * JNI wrapper for libbitech_llama.so (llama.cpp on Android NDK).
 * Supports live token streaming via onPartial callback and graceful abort.
 * Degrades cleanly to unavailable when compiled without LLAMA_CPP_DIR.
 */
object LlamaBridge {
    private val loaded: Boolean = runCatching {
        System.loadLibrary("bitech_llama")
        true
    }.getOrDefault(false)

    private val generationLock = Any()

    @Volatile
    private var activePartialListener: ((String) -> Unit)? = null

    val isAvailable: Boolean
        get() = loaded && runCatching { nativeHasEngine() }.getOrDefault(false)

    fun abort() {
        activePartialListener = null
        if (loaded) runCatching { nativeAbort() }
    }

    @Suppress("unused") // Invoked from JNI (llama_bridge.cpp)
    private fun onNativePartial(text: String) {
        val listener = activePartialListener ?: return
        val cleaned = text
            .replace("<think>", "")
            .replace("</think>", "")
            .trim()
        if (cleaned.isNotEmpty()) {
            listener.invoke(cleaned)
        }
    }

    fun generate(
        modelPath: String,
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int = 768,
        onPartial: ((String) -> Unit)? = null,
    ): String? {
        if (!isAvailable || maxTokens <= 0) return null
        return synchronized(generationLock) {
            activePartialListener = onPartial
            try {
                runCatching {
                    nativeGenerate(modelPath, systemPrompt, userPrompt, maxTokens, onPartial != null)
                }.getOrNull()
                    ?.replace("<think>", "")
                    ?.replace("</think>", "")
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
            } finally {
                activePartialListener = null
            }
        }
    }

    private external fun nativeHasEngine(): Boolean
    private external fun nativeAbort()
    private external fun nativeGenerate(
        modelPath: String,
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int,
        emitPartial: Boolean,
    ): String?
}
