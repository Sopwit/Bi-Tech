#include <atomic>
#include <jni.h>
#include <string>

#if BITECH_HAS_LLAMA
#include "llama.h"
#include <vector>
#endif

namespace {
std::atomic<bool> g_abort{false};

#if BITECH_HAS_LLAMA
bool abort_callback(void* /*data*/) {
    return g_abort.load(std::memory_order_relaxed);
}
#endif
}  // namespace

extern "C" JNIEXPORT jboolean JNICALL
Java_com_sopwit_bitech_LlamaBridge_nativeHasEngine(JNIEnv* /*env*/, jobject /*thiz*/) {
#if BITECH_HAS_LLAMA
    return JNI_TRUE;
#else
    return JNI_FALSE;
#endif
}

extern "C" JNIEXPORT void JNICALL
Java_com_sopwit_bitech_LlamaBridge_nativeAbort(JNIEnv* /*env*/, jobject /*thiz*/) {
    g_abort.store(true, std::memory_order_relaxed);
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_sopwit_bitech_LlamaBridge_nativeGenerate(
    JNIEnv* env,
    jobject thiz,
    jstring jModelPath,
    jstring jSystemPrompt,
    jstring jUserPrompt,
    jint maxTokens,
    jboolean emitPartial
) {
    g_abort.store(false, std::memory_order_relaxed);
#if !BITECH_HAS_LLAMA
    (void)thiz;
    (void)jModelPath;
    (void)jSystemPrompt;
    (void)jUserPrompt;
    (void)maxTokens;
    (void)emitPartial;
    return nullptr;
#else
    jmethodID partialMethod = nullptr;
    if (emitPartial == JNI_TRUE) {
        jclass cls = env->GetObjectClass(thiz);
        partialMethod = env->GetMethodID(cls, "onNativePartial", "(Ljava/lang/String;)V");
    }
    const char* modelPath = env->GetStringUTFChars(jModelPath, nullptr);
    const char* systemPrompt = env->GetStringUTFChars(jSystemPrompt, nullptr);
    const char* userPrompt = env->GetStringUTFChars(jUserPrompt, nullptr);

    std::string prompt = std::string("<|im_start|>system\n") + systemPrompt +
                         "<|im_end|>\n<|im_start|>user\n" + userPrompt +
                         "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";

    llama_backend_init();
    llama_model_params mparams = llama_model_default_params();
    mparams.n_gpu_layers = 0;  // Safe CPU default; Vulkan opt-in in Stage 5.
    llama_model* model = llama_model_load_from_file(modelPath, mparams);

    env->ReleaseStringUTFChars(jModelPath, modelPath);
    env->ReleaseStringUTFChars(jSystemPrompt, systemPrompt);
    env->ReleaseStringUTFChars(jUserPrompt, userPrompt);

    if (!model) {
        return nullptr;
    }

    llama_context_params cparams = llama_context_default_params();
    cparams.n_ctx = 2048;
    cparams.n_batch = 128;
    cparams.n_threads = 4;
    llama_context* ctx = llama_init_from_model(model, cparams);
    if (!ctx) {
        llama_model_free(model);
        return nullptr;
    }
    llama_set_abort_callback(ctx, abort_callback, nullptr);

    const llama_vocab* vocab = llama_model_get_vocab(model);
    std::vector<llama_token> tokens(2048);
    int n_tokens = llama_tokenize(
        vocab, prompt.c_str(), static_cast<int32_t>(prompt.size()),
        tokens.data(), static_cast<int32_t>(tokens.size()), false, true
    );
    if (n_tokens <= 0 || n_tokens + maxTokens > static_cast<int>(cparams.n_ctx)) {
        llama_free(ctx);
        llama_model_free(model);
        return nullptr;
    }
    tokens.resize(n_tokens);

    for (int offset = 0; offset < n_tokens && !g_abort.load(); offset += cparams.n_batch) {
        int count = std::min(static_cast<int>(cparams.n_batch), n_tokens - offset);
        if (llama_decode(ctx, llama_batch_get_one(tokens.data() + offset, count)) != 0) {
            llama_free(ctx);
            llama_model_free(model);
            return nullptr;
        }
    }

    llama_sampler* sampler = llama_sampler_chain_init(llama_sampler_chain_default_params());
    llama_sampler_chain_add(sampler, llama_sampler_init_penalties(64, 1.18f, 0.0f, 0.0f));
    llama_sampler_chain_add(sampler, llama_sampler_init_top_k(40));
    llama_sampler_chain_add(sampler, llama_sampler_init_top_p(0.9f, 1));
    llama_sampler_chain_add(sampler, llama_sampler_init_temp(0.45f));
    llama_sampler_chain_add(sampler, llama_sampler_init_dist(42));

    std::string output;
    for (int i = 0; i < maxTokens && !g_abort.load(); ++i) {
        llama_token tok = llama_sampler_sample(sampler, ctx, -1);
        if (llama_vocab_is_eog(vocab, tok)) break;
        char buf[256];
        int len = llama_token_to_piece(vocab, tok, buf, sizeof(buf), 0, false);
        if (len > 0) output.append(buf, len);
        if (partialMethod && (i % 2 == 1) && !output.empty()) {
            jstring partial = env->NewStringUTF(output.c_str());
            if (partial) {
                env->CallVoidMethod(thiz, partialMethod, partial);
                env->DeleteLocalRef(partial);
            }
        }
        if (llama_decode(ctx, llama_batch_get_one(&tok, 1)) != 0) break;
    }

    llama_sampler_free(sampler);
    llama_free(ctx);
    llama_model_free(model);
    return env->NewStringUTF(output.c_str());
#endif
}
