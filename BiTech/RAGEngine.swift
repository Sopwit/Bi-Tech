import Foundation

enum AnswerKind: Equatable, Sendable {
    case groundedSummary, sourceExcerpt, insufficientEvidence, restricted, unavailable
}

struct GroundedClaim: Identifiable, Sendable {
    let text: String
    let source: Article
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

    static func answer(_ query: String, useAI: Bool, categoryID: String?) async throws -> Answer {
        let normalized = query.lowercased(with: Locale(identifier: "tr"))
        if criticalTerms.contains(where: { normalized.contains($0) }) {
            return Answer(
                kind: .restricted,
                message: "Bu konuda onaylı bir müdahale rehberi bulunamadı. Acil bir durum varsa yerel acil yardım hizmetine ulaşın.",
                sources: []
            )
        }
        guard normalized.contains(where: { $0.isLetter || $0.isNumber }) else {
            return Answer(kind: .insufficientEvidence, message: "Aramak için bir konu yazın.", sources: [])
        }

        do {
            let matches = try await KnowledgeStore.shared.searchPassages(query, categoryID: categoryID)
            try Task.checkCancellation()
            if matches.isEmpty {
                let message = categoryID == nil
                    ? "Yerel kütüphanede bu soruyu destekleyen kaynak bulunamadı."
                    : "Seçili kategoride bu soruyu destekleyen kaynak bulunamadı."
                return Answer(kind: .insufficientEvidence, message: message, sources: [])
            }
            let fallback = Answer(
                kind: .sourceExcerpt,
                message: "Yerel kütüphaneden ilgili pasajlar",
                sources: matches
            )
            guard useAI else { return fallback }

            // The model sees topic labels and proposes IDs. It cannot supply
            // an assertion or citation that the local database did not return.
            let indices = try? await ModelStorage.shared.selectEvidence(query: query, candidates: matches)
            try Task.checkCancellation()
            guard let indices else { return fallback }
            if indices.isEmpty {
                return Answer(
                    kind: .insufficientEvidence,
                    message: "Bulunan konular soruyu doğrudan desteklemiyor.",
                    sources: []
                )
            }
            guard indices.allSatisfy({ matches.indices.contains($0) }) else { return fallback }
            let selected = indices.map { matches[$0] }
            let claims = try? await KnowledgeStore.shared.verifiedClaims(for: selected, query: query)
            try Task.checkCancellation()
            guard let claims else { return fallback }
            return Answer(
                kind: .groundedSummary,
                message: "Kaynaklardan çıkarılan kısa özet",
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
