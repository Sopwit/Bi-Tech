import Foundation

enum AnswerKind: Equatable, Sendable {
    case groundedSummary, sourceExcerpt, insufficientEvidence, restricted, unavailable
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

    init(kind: AnswerKind, message: String, sources: [Article], claims: [GroundedClaim] = []) {
        self.kind = kind
        self.message = message
        self.sources = sources
        self.claims = claims
    }
}

enum RAGEngine {
    private static let criticalTerms = [
        "acil", "kanama", "yaralan", "zehir", "boğul", "ilaç", "doz",
        "yangın", "patlayıcı", "silah", "nefes", "bayıl", "intihar",
        "kalp krizi", "kimyasal", "elektrik çarp", "deprem", "enkaz", "tahliye",
        "aşırı doz", "bilinci kapalı", "bilinç kaybı", "sel baskını",
        "ilk yardım", "yanık", "gaz kaçağı", "tsunami", "heyelan", "elektrik kazası"
    ]

    static func isLowRisk(_ text: String) -> Bool {
        let normalized = text.lowercased(with: Locale(identifier: "tr"))
        return !criticalTerms.contains(where: { normalized.contains($0) })
    }

    static func answer(_ query: String, useAI: Bool, categoryID: String?) async throws -> Answer {
        if !isLowRisk(query) {
            return Answer(
                kind: .restricted,
                message: "Bu konuda onaylı bir müdahale rehberi bulunamadı. Acil bir durum varsa yerel acil yardım hizmetine ulaşın. Bu sorgu yerel modele gönderilmedi.",
                sources: []
            )
        }
        guard query.contains(where: { $0.isLetter || $0.isNumber }) else {
            return Answer(kind: .insufficientEvidence, message: "Aramak için bir konu yazın.", sources: [])
        }

        do {
            let matches = try await KnowledgeStore.shared.searchPassages(query, categoryID: categoryID)
            try Task.checkCancellation()
            if matches.isEmpty {
                let message = categoryID == nil
                    ? "Yerel kütüphanede ilgili kaynak bulunamadı. Model çağrılmadı."
                    : "Seçili kategoride ilgili kaynak bulunamadı. Model çağrılmadı."
                return Answer(kind: .insufficientEvidence, message: message, sources: [])
            }
            func excerpts(_ message: String) -> Answer {
                Answer(kind: .sourceExcerpt, message: message, sources: matches)
            }

            guard useAI else {
                return excerpts("Yerel AI kapalı. Kütüphaneden bulunan pasajlar gösteriliyor.")
            }

            let eligible = Array(matches.filter { $0.license == "CC BY-SA 4.0" }.prefix(3))
            let evidence = try await KnowledgeStore.shared.verifiedClaims(for: eligible, query: query)
            try Task.checkCancellation()
            guard let evidence else {
                return excerpts("Türkçe yanıt üretmek için doğrulanabilen kaynak pasajı yetersiz. Arama sonuçları gösteriliyor.")
            }

            let generated: [GroundedClaim]?
            do {
                generated = try await ModelStorage.shared.generateAnswer(query: query, evidence: evidence)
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
            guard let claims = generated, !claims.isEmpty else {
                return excerpts("Kaynakların desteklediği bir yanıt doğrulanamadı. Arama sonuçları gösteriliyor.")
            }
            return Answer(
                kind: .groundedSummary,
                message: "Qwen3 · Kaynaklı Türkçe yanıt",
                sources: claims.map(\.source),
                claims: claims
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return Answer(kind: .unavailable, message: "Yerel kütüphane şu anda açılamıyor.", sources: [])
        }
    }
}
