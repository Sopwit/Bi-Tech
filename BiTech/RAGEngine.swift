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
    let guideSections: [ArticleSection]
    let emergencyCard: EmergencyCard?
    let generatedText: String?

    init(
        kind: AnswerKind,
        message: String,
        sources: [Article],
        claims: [GroundedClaim] = [],
        guideSections: [ArticleSection] = [],
        emergencyCard: EmergencyCard? = nil,
        generatedText: String? = nil
    ) {
        self.kind = kind
        self.message = message
        self.sources = sources
        self.claims = claims
        self.guideSections = guideSections
        self.emergencyCard = emergencyCard
        self.generatedText = generatedText
    }
}

enum RAGEngine {
    static func answer(
        _ query: String,
        useAI: Bool,
        categoryID: String?,
        history: String? = nil,
        strictGroundedOnly: Bool = true,
        onPartial: (@Sendable (String) -> Void)? = nil
    ) async throws -> Answer {
        try await answer(
            query, useAI: useAI, categoryID: categoryID, store: .shared,
            strictGroundedOnly: strictGroundedOnly,
            generate: { query, evidence in
                try await ModelStorage.shared.generateAnswer(query: query, evidence: evidence, history: history)
            },
            generateOpen: { query, context in
                try await ModelStorage.shared.generateOpenAnswer(query: query, context: context, history: history, onPartial: onPartial)
            }
        )
    }

    static func answer(
        _ query: String,
        useAI: Bool,
        categoryID: String?,
        store: KnowledgeStore,
        strictGroundedOnly: Bool = true,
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
            guard let first = matches.first else {
                if useAI && !strictGroundedOnly {
                    do {
                        if let text = try await generateOpen(query, []) {
                            try Task.checkCancellation()
                            return Answer(
                                kind: .generalAI,
                                message: "Yerel model · Kütüphane dışı yardımcı yanıt",
                                sources: [],
                                generatedText: text
                            )
                        }
                    } catch ModelStorage.SelectionError.missingModel {
                        return Answer(
                            kind: .insufficientEvidence,
                            message: "Yerel kütüphanede ilgili kaynak ve kurulu model bulunamadı.",
                            sources: []
                        )
                    } catch let failure as InferenceEngine.Failure {
                        try Task.checkCancellation()
                        let reason = failure.errorDescription ?? "Yerel model çalıştırılamadı."
                        return Answer(
                            kind: .insufficientEvidence,
                            message: "Yerel kütüphanede ilgili kaynak bulunamadı. \(reason)",
                            sources: []
                        )
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        try Task.checkCancellation()
                        return Answer(
                            kind: .insufficientEvidence,
                            message: "Yerel kütüphanede ilgili kaynak bulunamadı. Yerel model dosyasına erişilemedi.",
                            sources: []
                        )
                    }
                }
                let message = categoryID == nil
                    ? "Yerel kütüphanede ilgili kaynak bulunamadı. Model çağrılmadı."
                    : "Seçili kategoride ilgili kaynak bulunamadı. Model çağrılmadı."
                return Answer(kind: .insufficientEvidence, message: message, sources: [])
            }
            func excerpts(_ message: String) -> Answer {
                Answer(kind: .sourceExcerpt, message: message, sources: matches)
            }

            if strictGroundedOnly && first.license == "Bi-Tech Özgün Rehber (uzman onaylı değildir)" {
                let headings = KnowledgeStore.guideQuery(query).headings
                let sections: [ArticleSection]
                if headings.isEmpty {
                    sections = []
                } else {
                    sections = try await store.sections(articleID: first.articleID)
                        .filter { headings.contains($0.title) }
                }
                return Answer(
                    kind: .sourceExcerpt,
                    message: "Çevrimdışı rehberden alıntı",
                    sources: [first],
                    guideSections: sections
                )
            }
            guard useAI else {
                return excerpts("Yerel AI kapalı. Kütüphaneden bulunan pasajlar gösteriliyor.")
            }

            let eligible = Array(matches.filter {
                $0.license == "CC BY-SA 4.0" || $0.license == "Bi-Tech Özgün Rehber (uzman onaylı değildir)"
            }.prefix(3))
            if !strictGroundedOnly {
                do {
                    if let text = try await generateOpen(query, eligible) {
                        try Task.checkCancellation()
                        return Answer(
                            kind: .generalAI,
                            message: "Yerel model · Kütüphane destekli yanıt",
                            sources: eligible.isEmpty ? matches : eligible,
                            generatedText: text
                        )
                    }
                } catch ModelStorage.SelectionError.missingModel {
                    return excerpts("Yerel model dosyası bulunamadı. Kütüphane sonuçları gösteriliyor.")
                } catch let failure as InferenceEngine.Failure {
                    try Task.checkCancellation()
                    let reason = failure.errorDescription ?? "Yerel model çalıştırılamadı."
                    return excerpts("\(reason) Kütüphane sonuçları gösteriliyor.")
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    try Task.checkCancellation()
                    return excerpts("Yerel model dosyasına erişilemedi. Kütüphane sonuçları gösteriliyor.")
                }
            }
            let strictEligible = Array(matches.filter { $0.license == "CC BY-SA 4.0" }.prefix(3))
            if let evidence = try await store.verifiedClaims(for: strictEligible, query: query) {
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
                } catch is CancellationError {
                    throw CancellationError()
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
                return excerpts("Doğrulanmış özet üretilemedi. Kütüphane sonuçları gösteriliyor.")
            }
            try Task.checkCancellation()
            return excerpts("Türkçe yanıt üretmek için doğrulanabilen kaynak pasajı yetersiz. Kütüphane sonuçları gösteriliyor.")
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return Answer(kind: .unavailable, message: "Yerel kütüphane şu anda açılamıyor.", sources: [])
        }
    }

    private static func approvedCardAnswer(topic: SafetyRouter.Topic, store: KnowledgeStore) async throws -> Answer? {
        guard let region = Locale.current.region?.identifier else { return nil }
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
            return nil
        }
        return nil
    }

    private static func emergencyAnswer(topic: SafetyRouter.Topic, store: KnowledgeStore) async throws -> Answer {
        if let card = try await approvedCardAnswer(topic: topic, store: store) {
            return card
        }
        return safeRedirect(
            "Bu konu için bölgenizde onaylı bir acil bilgi kartı bulunamadı. Acil bir durum varsa yerel acil yardım hizmetine ulaşın. Bu sorgu yerel modele gönderilmedi."
        )
    }

    private static func safeRedirect(_ message: String) -> Answer {
        Answer(kind: .restricted, message: message, sources: [])
    }
}
