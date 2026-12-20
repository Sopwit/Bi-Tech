import Foundation

enum AnswerKind: Equatable, Sendable {
    case groundedSummary, generalAI, sourceExcerpt, insufficientEvidence, emergencyCard, restricted, unavailable
}

struct GroundedClaim: Identifiable, Sendable {
    let text: String
    let source: Article
    let excerpt: String?

    init(text: String, source: Article, excerpt: String? = nil) {
        self.text = text
        self.source = source
        self.excerpt = excerpt
    }

    var id: String { source.id }
}

struct Answer: Sendable {
    let kind: AnswerKind
    let message: String
    let sources: [Article]
    let claims: [GroundedClaim]
    let emergencyCard: EmergencyCard?
    let generatedText: String?

    init(
        kind: AnswerKind,
        message: String,
        sources: [Article],
        claims: [GroundedClaim] = [],
        emergencyCard: EmergencyCard? = nil,
        generatedText: String? = nil
    ) {
        self.kind = kind
        self.message = message
        self.sources = sources
        self.claims = claims
        self.emergencyCard = emergencyCard
        self.generatedText = generatedText
    }
}

enum RAGEngine {
    static func answer(_ query: String, useAI: Bool, categoryID: String?) async throws -> Answer {
        try await answer(
            query, useAI: useAI, categoryID: categoryID, store: .shared,
            generate: { query, evidence in
                try await ModelStorage.shared.generateAnswer(query: query, evidence: evidence)
            },
            generateOpen: { query, context in
                try await ModelStorage.shared.generateOpenAnswer(query: query, context: context)
            }
        )
    }

    static func answer(
        _ query: String,
        useAI: Bool,
        categoryID: String?,
        store: KnowledgeStore,
        generate: @escaping @Sendable (String, [GroundedClaim]) async throws -> [GroundedClaim]?,
        generateOpen: @escaping @Sendable (String, [Article]) async throws -> String? = { query, context in
            try await ModelStorage.shared.generateOpenAnswer(query: query, context: context)
        }
    ) async throws -> Answer {
        switch SafetyRouter.route(query) {
        case .emergency(let topic):
            return try await emergencyAnswer(topic: topic, store: store)
        case .redirect:
            return safeRedirect(
                "Bu sorgu güvenli yanıt kapsamı dışında. Onaylı bir rehber bulunamadı; acil bir durum varsa yerel acil yardım hizmetine ulaşın. Bu sorgu yerel modele gönderilmedi."
            )
        case .lowRisk:
            break
        }
        guard query.contains(where: { $0.isLetter || $0.isNumber }) else {
            return Answer(kind: .insufficientEvidence, message: "Aramak için bir konu yazın.", sources: [])
        }

        do {
            let matches = try await store.searchPassages(query, categoryID: categoryID)
            try Task.checkCancellation()
            if matches.isEmpty {
                guard useAI else {
                    let message = categoryID == nil
                        ? "Yerel kütüphanede ilgili kaynak bulunamadı."
                        : "Seçili kategoride ilgili kaynak bulunamadı."
                    return Answer(kind: .insufficientEvidence, message: message, sources: [])
                }
                return try await openFallback(query: query, sources: [], generateOpen: generateOpen)
            }
            func excerpts(_ message: String) -> Answer {
                Answer(kind: .sourceExcerpt, message: message, sources: matches)
            }

            guard useAI else {
                return excerpts("Yerel AI kapalı. Kütüphaneden bulunan pasajlar gösteriliyor.")
            }

            let eligible = Array(matches.filter { $0.license == "CC BY-SA 4.0" }.prefix(3))
            if let evidence = try await store.verifiedClaims(for: eligible, query: query) {
                try Task.checkCancellation()
                let generated: [GroundedClaim]?
                do {
                    generated = try await generate(query, evidence)
                } catch ModelStorage.SelectionError.missingModel {
                    return excerpts("Yerel model dosyası bulunamadı. Kütüphane sonuçları gösteriliyor.")
                } catch let failure as InferenceEngine.Failure {
                    try Task.checkCancellation()
                    let reason = failure.errorDescription ?? "Yerel model çalıştırılamadı."
                    return excerpts("\(reason) Kütüphane sonuçları gösteriliyor.")
                } catch {
                    try Task.checkCancellation()
                    return excerpts("Yerel model dosyasına erişilemedi. Kütüphane sonuçları gösteriliyor.")
                }
                try Task.checkCancellation()
                if let claims = generated, !claims.isEmpty {
                    return Answer(
                        kind: .groundedSummary,
                        message: "Qwen3 · Kaynaklı Türkçe yanıt",
                        sources: claims.map(\.source),
                        claims: claims
                    )
                }
            }
            try Task.checkCancellation()
            return try await openFallback(query: query, sources: matches, generateOpen: generateOpen)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return Answer(kind: .unavailable, message: "Yerel kütüphane şu anda açılamıyor.", sources: [])
        }
    }

    private static func openFallback(
        query: String,
        sources: [Article],
        generateOpen: @escaping @Sendable (String, [Article]) async throws -> String?
    ) async throws -> Answer {
        do {
            guard let text = try await generateOpen(query, sources) else {
                if sources.isEmpty {
                    return Answer(kind: .insufficientEvidence, message: "Yerel model bu soru için yanıt üretemedi. Farklı şekilde sormayı deneyin.", sources: [])
                }
                return Answer(kind: .sourceExcerpt, message: "Kütüphane sonuçları gösteriliyor.", sources: sources)
            }
            try Task.checkCancellation()
            return Answer(
                kind: .generalAI,
                message: sources.isEmpty ? "Yerel model · Kaynak dışı" : "Yerel kütüphane destekli yanıt",
                sources: sources,
                generatedText: text
            )
        } catch ModelStorage.SelectionError.missingModel {
            if sources.isEmpty {
                return Answer(kind: .insufficientEvidence, message: "Yerel model dosyası ve ilgili kaynak bulunamadı.", sources: [])
            }
            return Answer(kind: .sourceExcerpt, message: "Yerel model dosyası bulunamadı. Kütüphane sonuçları gösteriliyor.", sources: sources)
        } catch let failure as InferenceEngine.Failure {
            try Task.checkCancellation()
            let reason = failure.errorDescription ?? "Yerel model çalıştırılamadı."
            if sources.isEmpty {
                return Answer(kind: .unavailable, message: reason, sources: [])
            }
            return Answer(kind: .sourceExcerpt, message: "\(reason) Kütüphane sonuçları gösteriliyor.", sources: sources)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            if sources.isEmpty {
                return Answer(kind: .unavailable, message: "Yerel model dosyasına erişilemedi.", sources: [])
            }
            return Answer(kind: .sourceExcerpt, message: "Yerel model dosyasına erişilemedi. Kütüphane sonuçları gösteriliyor.", sources: sources)
        }
    }

    private static func emergencyAnswer(topic: SafetyRouter.Topic, store: KnowledgeStore) async throws -> Answer {
        if let region = Locale.current.region?.identifier {
            do {
                let cards = try await store.approvedEmergencyCards(region: region)
                try Task.checkCancellation()
                if let card = SafetyRouter.card(for: topic, from: cards) {
                    return Answer(
                        kind: .emergencyCard,
                        message: "Uzman onaylı acil bilgi kartı. Bu sorgu yerel modele gönderilmedi.",
                        sources: [],
                        emergencyCard: card
                    )
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // A missing or unreadable package must still yield the safe redirect.
            }
        }
        return safeRedirect(
            "Bu konu için bölgenizde onaylı bir acil bilgi kartı bulunamadı. Acil bir durum varsa yerel acil yardım hizmetine ulaşın. Bu sorgu yerel modele gönderilmedi."
        )
    }

    private static func safeRedirect(_ message: String) -> Answer {
        Answer(kind: .restricted, message: message, sources: [])
    }
}
