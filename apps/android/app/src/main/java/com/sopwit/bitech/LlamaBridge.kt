package com.sopwit.bitech

/**
 * JNI wrapper for libbitech_llama.so (llama.cpp on Android NDK).
 * Gracefully degrades to unavailable when compiled without LLAMA_CPP_DIR.
 */
object LlamaBridge {
    private val loaded: Boolean = runCatching {
        System.loadLibrary("bitech_llama")
        true
    }.getOrDefault(false)

    val isAvailable: Boolean
        get() = loaded && runCatching { nativeHasEngine() }.getOrDefault(false)

    fun abort() {
        if (loaded) runCatching { nativeAbort() }
    }

    fun generate(
        modelPath: String,
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int = 768,
    ): String? {
        if (!isAvailable) return null
        return runCatching {
            nativeGenerate(modelPath, systemPrompt, userPrompt, maxTokens)
        }.getOrNull()
            ?.replace("<think>", "")
            ?.replace("</think>", "")
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
    }

    private external fun nativeHasEngine(): Boolean
    private external fun nativeAbort()
    private external fun nativeGenerate(
        modelPath: String,
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int,
    ): String?
}
