import Foundation
import llama

enum InferenceEngine {
    enum Failure: Error {
        case model, context, tokenBudget, decode
    }

    static func selectEvidence(modelURL: URL, query: String, candidates: [Article]) throws -> [Int]? {
        llama_backend_init()
        defer { llama_backend_free() }
        try Task.checkCancellation()

        func load(gpuLayers: Int32) -> OpaquePointer? {
            var parameters = llama_model_default_params()
            parameters.n_gpu_layers = gpuLayers
            return modelURL.path.withCString { llama_model_load_from_file($0, parameters) }
        }

        var settings = llama_context_default_params()
        settings.n_ctx = 2048
        settings.n_batch = 512
        settings.n_threads = 2
        settings.n_threads_batch = 2

        // Simulator runs on CPU. The physical device tries Metal before CPU.
        let layers: [Int32]
        #if targetEnvironment(simulator)
        layers = [0]
        #else
        layers = [99, 0]
        #endif

        for layerCount in layers {
            try Task.checkCancellation()
            guard let model = load(gpuLayers: layerCount) else { continue }
            defer { llama_model_free(model) }
            guard let context = llama_init_from_model(model, settings) else { continue }
            defer { llama_free(context) }

            let choices = candidates.enumerated().map { index, candidate in
                let section = candidate.passage?.section ?? candidate.title
                return "\(index + 1): \(candidate.title) / \(section)"
            }.joined(separator: "\n")
            // Qwen3 non-thinking chat template. User content is tokenized separately.
            do {
                let response = try complete(
                    model: model, context: context,
                    user: "Soru: \(String(query.prefix(256)))\nAday makale ve bölüm başlıkları:\n\(choices)"
                )
                return evidenceIndices(response, candidateCount: candidates.count)
            } catch Failure.decode where layerCount != 0 {
                continue
            }
        }
        throw Failure.model
    }

    private static func evidenceIndices(_ output: String, candidateCount: Int) -> [Int]? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "0" { return [] }
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count) else { return nil }
        var selected: [Int] = []
        for part in parts {
            let value = part.trimmingCharacters(in: .whitespaces)
            guard value.utf8.count == 1, let digit = value.utf8.first, (49...53).contains(digit) else {
                return nil
            }
            let index = Int(digit - 49)
            guard index < candidateCount, !selected.contains(index) else { return nil }
            selected.append(index)
        }
        return selected
    }

    private static func complete(model: OpaquePointer, context: OpaquePointer, user: String) throws -> String {
        guard let vocabulary = llama_model_get_vocab(model) else { throw Failure.model }

        func tokenize(_ text: String, special: Bool) throws -> [llama_token] {
            var result = [llama_token](repeating: 0, count: 2048)
            let count = text.withCString { string in
                result.withUnsafeMutableBufferPointer { buffer in
                    llama_tokenize(
                        vocabulary, string, Int32(text.utf8.count),
                        buffer.baseAddress, Int32(buffer.count), false, special
                    )
                }
            }
            guard count >= 0 else { throw Failure.tokenBudget }
            return Array(result.prefix(Int(count)))
        }

        let prefix = "<|im_start|>system\nSoruya doğrudan uyan en fazla iki kaynak numarası seç. Tek kaynak için 1, iki kaynak için 1,2 biçimini kullan. Uygun kaynak yoksa 0 yaz. Sayı ve virgül dışında çıktı verme.<|im_end|>\n<|im_start|>user\n"
        let suffix = "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
        var prompt = try tokenize(prefix, special: true)
        prompt += try tokenize(user, special: false)
        prompt += try tokenize(suffix, special: true)
        let outputLimit = 12
        guard !prompt.isEmpty,
              prompt.count <= Int(llama_n_batch(context)),
              prompt.count + outputLimit <= Int(llama_n_ctx(context)) else {
            throw Failure.tokenBudget
        }
        guard let sampler = llama_sampler_init_greedy() else { throw Failure.context }
        defer { llama_sampler_free(sampler) }

        try Task.checkCancellation()
        let promptResult = prompt.withUnsafeMutableBufferPointer {
            llama_decode(context, llama_batch_get_one($0.baseAddress, Int32($0.count)))
        }
        guard promptResult == 0 else { throw Failure.decode }

        var output = [UInt8]()
        for _ in 0..<outputLimit {
            try Task.checkCancellation()
            var token = llama_sampler_sample(sampler, context, -1)
            if llama_vocab_is_eog(vocabulary, token) { break }
            var piece = [CChar](repeating: 0, count: 256)
            let size = piece.withUnsafeMutableBufferPointer {
                llama_token_to_piece(vocabulary, token, $0.baseAddress, Int32($0.count), 0, false)
            }
            guard size >= 0 else { throw Failure.decode }
            output.append(contentsOf: piece.prefix(Int(size)).map { UInt8(bitPattern: $0) })
            let result = withUnsafeMutablePointer(to: &token) {
                llama_decode(context, llama_batch_get_one($0, 1))
            }
            guard result == 0 else { throw Failure.decode }
        }
        return String(decoding: output, as: UTF8.self)
    }
}
