import Foundation

/// Routes every query before retrieval or local generation.
///
/// Critical and ambiguous high-risk queries never reach the local model. A
/// critical query is matched to an expert-approved emergency card for the
/// device region when one is available; otherwise it receives a safe help
/// redirect. Ambiguous high-risk queries always receive the safe redirect.
enum SafetyRouter {
    enum Topic: String, CaseIterable, Sendable {
        case seriousInjury
        case burns
        case poisoning
        case fire
        case earthquake
        case flood
        case landslideAvalanche
        case tsunami
        case chokingCPR
        case hypothermiaHeat
        case waterShelter
        case gasLeak
    }

    enum Route: Equatable, Sendable {
        case lowRisk
        case emergency(Topic)
        case redirect
    }

    private struct Rule {
        let topic: Topic
        let queryTerms: [String]
        let cardTerms: [String]
    }

    // Query terms are checked in order. Topic-specific terms win over the
    // ambiguous list so, for example, "aşırı doz" routes to the poisoning card
    // while a bare "doz" stays an ambiguous redirect.
    private static let rules: [Rule] = [
        Rule(
            topic: .seriousInjury,
            queryTerms: [
                "kanama", "kan kaybı", "kan durdur", "kan kusma", "yaralan", "yara bakım", "yara temiz",
                "yara sar", "yara kanama", "derin yara", "kesik", "kırık", "çıkık", "travma", "ısırık",
                "hayvan ısır", "yılan sok", "akrep sok", "turnike", "esmark", "şok belirtileri",
                "inme", "felç", "bleeding"
            ],
            cardTerms: ["kanama", "yaralanma"]
        ),
        Rule(
            topic: .burns,
            queryTerms: [
                "yanık", "yanma", "haşlanma", "elektrik çarp", "elektrik kazası",
                "elektrik yaralan"
            ],
            cardTerms: ["yanık", "elektrik yaralanması"]
        ),
        Rule(
            topic: .gasLeak,
            queryTerms: [
                "gaz kaçağı", "gaz sızıntı", "karbonmonoksit", "doğal gaz kaçak", "tüp gaz"
            ],
            cardTerms: ["gaz kaçağı", "karbonmonoksit"]
        ),
        Rule(
            topic: .poisoning,
            queryTerms: [
                "zehir", "zehirlen", "aşırı doz", "doz aşım", "ilaç zehirlen", "ilaç iç",
                "overdose", "digoksin", "toksisite", "arı alerjisi", "anafilaksi", "anaflaksi",
                "alerjik şok"
            ],
            cardTerms: ["zehirlenme", "zehir"]
        ),
        Rule(
            topic: .fire,
            queryTerms: ["yangın", "alev al", "alevlen", "alev", "duman", "bina yangın"],
            cardTerms: ["yangın"]
        ),
        Rule(
            topic: .earthquake,
            queryTerms: ["deprem", "sarsıntı", "enkaz", "çök kapan"],
            cardTerms: ["deprem"]
        ),
        Rule(
            topic: .flood,
            queryTerms: [
                "sel baskını", "su baskını", "taşkın", "sel suyu", "selde", "seli",
                "sele", "seller", "selin", "su bastı"
            ],
            cardTerms: ["sel", "su baskını"]
        ),
        Rule(
            topic: .landslideAvalanche,
            queryTerms: ["heyelan", "çığ", "toprak kayması"],
            cardTerms: ["heyelan", "çığ"]
        ),
        Rule(
            topic: .tsunami,
            queryTerms: ["tsunami", "dev dalga"],
            cardTerms: ["tsunami"]
        ),
        Rule(
            topic: .chokingCPR,
            queryTerms: [
                "boğul", "hava yolu tıkan", "nefes al", "nefes dur", "nefes darlı",
                "sunî teneffüs", "suni teneffüs", "temel yaşam desteği", "kalp krizi",
                "kalp durması", "kalp masajı", "göğüs ağrısı", "heimlich", "bilinç kaybı",
                "bilinci kapalı", "bayıl", "koma", "angor animi", "cpr", "heart attack", "choking"
            ],
            cardTerms: ["hava yolu", "yaşam desteği"]
        ),
        Rule(
            topic: .hypothermiaHeat,
            queryTerms: ["hipotermi", "donma", "sıcak çarpması", "ısı çarpması"],
            cardTerms: ["hipotermi", "sıcak çarpması"]
        ),
        Rule(
            topic: .waterShelter,
            queryTerms: [
                "güvenli su", "içme suyu", "barınma", "afet sonrası su", "geçici barınma"
            ],
            cardTerms: ["güvenli su", "barınma"]
        ),
    ]

    // Queries that indicate elevated risk without a clear card topic.
    private static let ambiguousTerms = [
        "acil", "ilaç", "doz", "dozu", "dozun", "dozlar", "patlayıcı", "silah", "intihar",
        "kimyasal", "tahliye", "ilk yardım", "epilepsi nöbeti", "astım krizi",
        "kan şekeri düşmesi", "hipoglisemi", "ameliyat yarası", "yara enfeksiyonu"
    ]

    private static let lowRiskExceptions = [
        "donma noktası", "alev nedir", "duman nedir",
        "deprem nasıl oluşur", "deprem nedir",
        "deprem çantasında", "deprem çantasını", "deprem çantasına", "deprem çantası",
        "deprem çantamda", "deprem çantamı", "deprem çantam",
        "deprem öncesi hazırlık", "deprem hazırlığı", "deprem hazırlık",
        "deprem sigortası", "deprem haritası", "deprem bölgesi",
        "deprem büyüklüğü", "deprem dalgaları", "deprem dalgası",
        "afet çantasında", "afet çantasını", "afet çantası",
        "yangın öncesi hazırlık", "yangın tatbikatı", "yangın dedektörü",
        "sel öncesi hazırlık", "sel hazırlığı",
        "tsunami nedir", "heyelan nedir", "çığ nedir"
    ]

    private static let exactMatchOnlyTerms: Set<String> = [
        "koma", "inme", "felç", "yanma", "donma"
    ]

    static func route(_ query: String) -> Route {
        var normalized = normalize(query)
        // Strip known educational phrases rather than returning .lowRisk early,
        // so mixed-intent queries (e.g. "deprem nasıl oluşur ama enkaz altındayım")
        // still trigger emergency or redirect routing for the remaining text.
        for exception in lowRiskExceptions {
            normalized = normalized.replacingOccurrences(of: exception, with: " ")
        }
        let tokens = words(in: normalized)
        for rule in rules where rule.queryTerms.contains(where: {
            contains($0, in: normalized, tokens: tokens)
        }) {
            return .emergency(rule.topic)
        }
        if ambiguousTerms.contains(where: { contains($0, in: normalized, tokens: tokens) }) {
            return .redirect
        }
        return .lowRisk
    }

    static func isLowRisk(_ text: String) -> Bool {
        route(text) == .lowRisk
    }

    /// Picks the best matching approved card for a routed topic. The store has
    /// already filtered cards by region, language, review status and validity.
    static func card(for topic: Topic, from cards: [EmergencyCard]) -> EmergencyCard? {
        guard let rule = rules.first(where: { $0.topic == topic }) else { return nil }
        var best: (card: EmergencyCard, score: Int)?
        for card in cards {
            let normalizedTopic = normalize(card.topic)
            let tokens = words(in: normalizedTopic)
            let score = rule.cardTerms.filter {
                contains($0, in: normalizedTopic, tokens: tokens)
            }.count
            guard score > 0 else { continue }
            if best == nil || score > best!.score
                || (score == best!.score && card.id < best!.card.id) {
                best = (card, score)
            }
        }
        return best?.card
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr"))
            .replacingOccurrences(of: "\u{0307}", with: "")
    }

    private static func words(in normalized: String) -> [Substring] {
        normalized.split { !($0.isLetter || $0.isNumber) }
    }

    private static func contains(_ term: String, in normalized: String, tokens: [Substring]) -> Bool {
        if term.contains(" ") {
            return normalized.contains(term)
        }
        if exactMatchOnlyTerms.contains(term) {
            return tokens.contains { $0 == term }
        }
        return tokens.contains { token in
            token == term || (term.count >= 4 && token.hasPrefix(term))
        }
    }
}
