import CryptoKit
import Foundation
import NaturalLanguage
import SQLite3

struct PassageEvidence: Sendable {
    let id: Int64
    let section: String
    let ordinal: Int
}

struct ArticleSection: Identifiable, Sendable {
    let id: Int64
    let title: String
    var text: String
}

struct Article: Identifiable, Sendable {
    static let readingCategoryID = "stories"

    let articleID: Int64
    let passage: PassageEvidence?
    var id: String {
        if let passage { return "passage-\(passage.id)" }
        return "article-\(articleID)"
    }
    let title: String
    let text: String
    let source: String
    let revision: String
    let sourceURL: URL?
    let category: String
    let license: String
    let licenseURL: URL?
    let sourceHistoryURL: URL?
    let authors: String
    let sourceUpdatedAt: String
    let sourceRetrievedAt: String?
    let sourceChanges: String
    let isSourceDirectory: Bool
    var categoryID = ""

    var isReadingEntry: Bool { categoryID == Self.readingCategoryID }
}

struct LibraryCategory: Identifiable, Sendable {
    let id: String
    let name: String
    let parentID: String?
    let articleCount: Int
}

struct EmergencyCard: Identifiable, Sendable {
    let id: Int64
    let topic: String
    let text: String
    let source: String
    let sourceURL: URL
    let sourceRevision: String
    let license: String
    let reviewedAt: String
    let expiresAt: String
}

actor KnowledgeStore {
    static let shared = KnowledgeStore()
    private let databasePath: String?
    private var cachedConnection: OpaquePointer?

    init(databasePath: String? = nil) {
        self.databasePath = databasePath
    }

    deinit {
        if let cachedConnection {
            sqlite3_close(cachedConnection)
        }
    }

    private static let questionWords: Set<Substring> = [
        "nedir", "nasıl", "ne", "demek", "nelerdir", "neler", "bir", "ve", "ile", "hakkında",
        "çalışır", "bana", "söyle", "anlat", "açıkla", "detaylı", "kısa", "bilgi", "ver",
        "kullanılır", "kullanırım", "kullanacağım", "kullancam", "kullanmak", "kullan",
        "yapılır", "yaparım", "yapacağım", "yapcam", "yapmak", "işe", "yarar", "neydi",
        "mi", "mı", "mu", "mü", "için", "gibi", "kadar", "olan", "var", "yok", "bu", "şu", "o",
        "da", "de", "ta", "te", "ya", "veya", "ama", "fakat", "en", "çok", "daha", "hangi",
        "hangisi", "nerede", "nereden", "kim", "neden", "niye", "niçin", "bulunur",
        "bulurum", "edilir", "ederim", "olur", "olmak", "lazım", "gerek", "gerekir", "istiyorum",
        "sadece", "yalnızca", "şimdi", "yapmalıyım", "bulabilirim", "almalıyım", "koymalıyım", "ayrıca"
    ]

    private static let turkishSuffixes: [String] = [
        "larımızdan", "lerimizden", "larından", "lerinden", "larımızda", "lerimizde",
        "larındaki", "lerindeki", "larımızı", "lerimizi", "larını", "lerini",
        "larının", "lerinin", "larına", "lerine", "larında", "lerinde",
        "lardan", "lerden", "larımız", "lerimiz", "larım", "lerim",
        "sından", "sinden", "sundan", "sünden", "ndan", "nden",
        "daki", "deki", "taki", "teki", "ıyla", "iyle", "uyla", "üyle",
        "ylar", "yler", "ların", "lerin", "lara", "lere", "ları", "leri",
        "ında", "inde", "unda", "ünde", "sını", "sini", "sunu", "sünü",
        "sına", "sine", "suna", "süne", "sında", "sinde", "sunda", "sünde",
        "nın", "nin", "nun", "nün", "dan", "den", "tan", "ten",
        "yla", "yle", "lar", "ler", "lık", "lik", "luk", "lük",
        "cam", "cem", "acağım", "eceğim", "umu", "ümü", "ımı", "imi", "dum", "düm", "di", "dı", "ma", "me", "m",
        "yı", "yi", "yu", "yü", "ya", "ye", "da", "de", "ta", "te",
        "ın", "in", "un", "ün", "na", "ne", "la", "le", "ı", "i", "u", "ü", "a", "e"
    ]

    private static let howToMarkers: [String] = [
        "nasıl", "yakcam", "yakacağım", "yapcam", "yapacağım",
        "kurcam", "kuracağım", "kullancam", "kullanacağım",
        "yaparım", "yakarım", "kurarım", "kullanırım",
        "tarif", "adım adım"
    ]

    private static let guideQuestions: [(heading: String, phrases: [String])] = [
        ("Sınırlar ve yardım", ["hangi durumlarda yapılmaz", "ne zaman yapılmaz", "ne zaman yardım almalıyım", "ne zaman doktora gidilir"]),
        ("Süre ve takip", ["ne kadar süre kalır", "ne kadar süreyle", "ne kadar kalmalı", "ne kadar sürer", "kaç dakika sürer", "kaç gün sürer", "kaç saat sürer", "ne zaman değiştirilir", "ne sıklıkla", "ne sıklıkta", "kaç günde bir", "kaç günde"]),
        ("Hangi durumlarda kullanılır?", ["hangi durumlarda yapılır", "hangi durumlarda kullanılır", "hangi konularda yapılır", "hangi konular da yapılır", "hangi konularda kullanılır", "ne zaman kullanılır", "ne zaman yapılır", "hangi durumlarda"]),
        ("Ne işe yarar?", ["ne işe yarar", "neden kullanılır", "neden yapılır", "ne için kullanılır", "amacı nedir", "nedir"]),
        ("Nasıl uygulanır?", ["nasıl uygulanır", "nasıl yapılır", "nasıl"])
    ]

    static func guideQuery(_ input: String) -> (text: String, headings: [String]) {
        let words = input.lowercased(with: Locale(identifier: "tr"))
            .split { !$0.isLetter && !$0.isNumber }
        var topic = " " + words.joined(separator: " ") + " "
        var headings: [String] = []
        for (heading, phrases) in guideQuestions {
            var found = false
            for phrase in phrases {
                let pattern = " \(phrase) "
                if topic.contains(pattern) {
                    topic = topic.replacingOccurrences(of: pattern, with: " ")
                    found = true
                }
            }
            if found { headings.append(heading) }
        }
        return (topic.trimmingCharacters(in: .whitespacesAndNewlines), headings)
    }

    private static func isHowToQuery(_ text: String) -> Bool {
        let lower = text.lowercased(with: Locale(identifier: "tr"))
        return howToMarkers.contains(where: { lower.contains($0) })
    }

    private static func turkishStem(_ token: Substring) -> String {
        if ["yakcam", "yakacağım", "yakarım"].contains(token) { return "yak" }
        var word = String(token)
        for _ in 0..<2 {
            var matched = false
            for suffix in turkishSuffixes {
                if word.hasSuffix(suffix) && word.count - suffix.count >= 4 {
                    word.removeLast(suffix.count)
                    matched = true
                    break
                }
            }
            if !matched { break }
        }
        return word
    }

    private static let turkishSynonyms: [String: [String]] = [
        "gemici": ["izbarço"],
        "ilmek": ["düğüm", "halka"],
        "kropi": ["sekizli"],
        "çakı": ["bıçak", "alet"],
        "çadır": ["barınak"],
        "kıvılcım": ["ateş"],
        "çıra": ["ateş"],
        "lamba": ["fener", "aydınlatma"],
        "kuzey": ["pusula", "kutup"],
        "radyo": ["telsiz", "haberleşme"],
        "düdük": ["sinyal", "haberleşme"],
        "dezenfektan": ["hijyen", "sabun"],
        "filtre": ["arıtma", "süzme"],
        "üşüme": ["hipotermi", "ısı"],
        "taşkın": ["sel"],
        "yaralanma": ["kanama", "sargı"]
    ]

    private static func termVariants(for term: Substring, passages: Bool) -> [String] {
        let raw = String(term)
        let stem = turkishStem(term)
        var candidates: [String] = [raw]
        if stem != raw { candidates.append(stem) }
        for key in [raw, stem] {
            if let syns = turkishSynonyms[key] {
                candidates.append(contentsOf: syns)
            }
        }
        var seen: Set<String> = []
        return candidates.compactMap { candidate in
            guard seen.insert(candidate).inserted else { return nil }
            if passages {
                return candidate == raw ? "\"\(candidate)\"" : "\"\(candidate)\"*"
            }
            return candidate.count >= 4 ? "\"\(candidate)\"*" : "\"\(candidate)\""
        }
    }

    private static func filterByTermOverlap(_ articles: [Article], terms: [Substring]) -> [Article] {
        guard terms.count >= 2, articles.count > 1 else { return articles }
        let groups = terms.map { term -> Set<String> in
            let raw = String(term)
            let stem = turkishStem(term)
            var set: Set<String> = [raw, stem]
            if let syns = turkishSynonyms[raw] { set.formUnion(syns) }
            if let syns = turkishSynonyms[stem] { set.formUnion(syns) }
            return set
        }
        let scored = articles.map { article -> (article: Article, hitGroups: Int, titleHits: Int) in
            let title = article.title.lowercased(with: Locale(identifier: "tr"))
            let body = article.text.lowercased(with: Locale(identifier: "tr"))
            var hitGroups = 0
            var titleHits = 0
            for group in groups {
                let inTitle = group.contains(where: { title.contains($0) })
                let inBody = inTitle || group.contains(where: { body.contains($0) })
                if inBody { hitGroups += 1 }
                if inTitle { titleHits += 1 }
            }
            return (article, hitGroups, titleHits)
        }
        let maxHits = scored.map(\.hitGroups).max() ?? 0
        let filtered = maxHits >= 2 ? scored.filter { $0.hitGroups >= 2 } : scored
        return filtered
            .sorted {
                if $0.hitGroups != $1.hitGroups { return $0.hitGroups > $1.hitGroups }
                return $0.titleHits > $1.titleHits
            }
            .map(\.article)
    }

    private static func searchWords(in text: String) -> [Substring] {
        let normalized = text.lowercased(with: Locale(identifier: "tr"))
        return normalized.split { !$0.isLetter && !$0.isNumber }
            .filter { $0.count >= 2 && !questionWords.contains($0) }
            .map { $0 == "çakım" ? "çakı" : $0 }
    }

    private enum StoreError: Error {
        case missingDatabase, openFailed, queryFailed
    }

    private func openDatabase() throws -> OpaquePointer {
        if let cachedConnection {
            return cachedConnection
        }
        let path: String
        if let databasePath {
            path = databasePath
        } else {
            guard let bundled = Bundle.main.path(forResource: "knowledge", ofType: "db") else {
                throw StoreError.missingDatabase
            }
            path = bundled
        }

        var database: OpaquePointer?
        guard sqlite3_open_v2(path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              let database else {
            sqlite3_close(database)
            throw StoreError.openFailed
        }
        cachedConnection = database
        return database
    }

    func categories() throws -> [LibraryCategory] {
        let database = try openDatabase()

        let sql = """
            WITH RECURSIVE descendants(root_id, id) AS (
                SELECT id, id FROM categories
                UNION ALL
                SELECT d.root_id, c.id
                FROM categories c
                JOIN descendants d ON c.parent_id = d.id
            ),
            indexed_articles AS (
                SELECT DISTINCT a.id, a.category_id
                FROM chunks c
                JOIN articles a ON a.id = c.article_id
                WHERE length(trim(c.body)) > 0 AND a.review_status = 'editorial'
                  AND (a.risk = 'general' OR a.record_type = 'directory')
            )
            SELECT category.id, category.name, category.parent_id, COUNT(DISTINCT a.id)
            FROM categories category
            JOIN descendants d ON d.root_id = category.id
            LEFT JOIN indexed_articles a ON a.category_id = d.id
            GROUP BY category.id, category.name, category.parent_id, category.sort_order
            ORDER BY category.parent_id IS NOT NULL, category.sort_order, category.id
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StoreError.queryFailed
        }

        var categories: [LibraryCategory] = []
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            if let id = sqlite3_column_text(statement, 0),
               let name = sqlite3_column_text(statement, 1) {
                categories.append(LibraryCategory(
                    id: String(cString: id),
                    name: String(cString: name),
                    parentID: sqlite3_column_text(statement, 2).map { String(cString: $0) },
                    articleCount: Int(sqlite3_column_int64(statement, 3))
                ))
            }
            result = sqlite3_step(statement)
        }
        guard result == SQLITE_DONE else { throw StoreError.queryFailed }
        return categories
    }

    func databaseMetadata() throws -> [String: String] {
        let database = try openDatabase()

        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, "SELECT key, value FROM db_metadata", -1, &statement, nil) == SQLITE_OK else {
            return [:]
        }

        var metadata: [String: String] = [:]
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            if let key = sqlite3_column_text(statement, 0),
               let value = sqlite3_column_text(statement, 1) {
                metadata[String(cString: key)] = String(cString: value)
            }
            result = sqlite3_step(statement)
        }
        return metadata
    }

    func approvedEmergencyCards(region: String) throws -> [EmergencyCard] {
        let database = try openDatabase()
        let sql = """
            SELECT id, topic, approved_text, source, source_url, source_revision,
                   license, reviewed_at, expires_at
            FROM emergency_cards
            WHERE region = ?1 AND language = 'tr' AND review_status = 'approved'
              AND date(reviewed_at) <= date('now') AND date(expires_at) > date('now')
              AND length(trim(reviewer)) > 0 AND length(trim(approved_text)) > 0
              AND length(trim(source)) > 0 AND length(trim(source_revision)) > 0
              AND length(trim(license)) > 0 AND length(trim(topic)) > 0
            ORDER BY topic, id
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_bind_text(statement, 1, region, -1, transient) == SQLITE_OK else {
            throw StoreError.queryFailed
        }

        func column(_ index: Int32) -> String {
            guard let bytes = sqlite3_column_text(statement, index) else { return "" }
            return String(cString: bytes)
        }

        var cards: [EmergencyCard] = []
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            if let url = URL(string: column(4)), url.scheme == "https", url.host != nil {
                cards.append(EmergencyCard(
                    id: sqlite3_column_int64(statement, 0), topic: column(1),
                    text: column(2), source: column(3), sourceURL: url,
                    sourceRevision: column(5), license: column(6),
                    reviewedAt: column(7), expiresAt: column(8)
                ))
            }
            result = sqlite3_step(statement)
        }
        guard result == SQLITE_DONE else { throw StoreError.queryFailed }
        return cards
    }

    func suggestedPrompts(categoryID: String? = nil, limit: Int = 3) throws -> [String] {
        let database = try openDatabase()

        let sql = """
            SELECT a.title
            FROM articles a
            JOIN categories c ON c.id = a.category_id
            JOIN sources s ON s.id = a.source_id
            WHERE a.record_type = 'article' AND a.review_status = 'editorial'
              AND a.risk = 'general' AND a.category_id != 'stories'
              AND (?1 IS NULL OR c.id = ?1 OR c.parent_id = ?1)
            ORDER BY CASE WHEN s.license = 'Bi-Tech Özgün Rehber (uzman onaylı değildir)' THEN 0 ELSE 1 END,
                     a.id DESC
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StoreError.queryFailed
        }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        if let categoryID,
           sqlite3_bind_text(statement, 1, categoryID, -1, transient) != SQLITE_OK {
            throw StoreError.queryFailed
        }
        var prompts: [String] = []
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            if let bytes = sqlite3_column_text(statement, 0) {
                let title = String(cString: bytes)
                if SafetyRouter.isLowRisk(title) {
                    prompts.append(title)
                    if prompts.count == max(1, limit) { return prompts }
                }
            }
            result = sqlite3_step(statement)
        }
        guard result == SQLITE_DONE else { throw StoreError.queryFailed }
        return prompts
    }

    func search(_ input: String, categoryID: String? = nil) throws -> [Article] {
        try search(input, categoryID: categoryID, passages: false)
    }

    func searchPassages(_ input: String, categoryID: String?) throws -> [Article] {
        try search(input, categoryID: categoryID, passages: true)
    }

    func article(id: Int64) throws -> Article? {
        try search("", categoryID: nil, passages: false, articleID: id).first
    }

    func sections(articleID: Int64) throws -> [ArticleSection] {
        let database = try openDatabase()
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let sql = "SELECT id, section, body FROM chunks WHERE article_id = ?1 ORDER BY ordinal"
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_bind_int64(statement, 1, articleID) == SQLITE_OK else {
            throw StoreError.queryFailed
        }
        var sections: [ArticleSection] = []
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            if let title = sqlite3_column_text(statement, 1), let body = sqlite3_column_text(statement, 2) {
                let heading = String(cString: title)
                let text = String(cString: body)
                if let last = sections.indices.last, sections[last].title == heading {
                    sections[last].text += "\n\n" + text
                } else {
                    sections.append(.init(id: sqlite3_column_int64(statement, 0), title: heading, text: text))
                }
            }
            result = sqlite3_step(statement)
        }
        guard result == SQLITE_DONE else { throw StoreError.queryFailed }
        return sections
    }

    private func search(_ input: String, categoryID: String?, passages: Bool, articleID: Int64? = nil) throws -> [Article] {
        let database = try openDatabase()

        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let intent = passages ? Self.guideQuery(trimmed) : (text: trimmed, headings: [])
        let words = Self.searchWords(in: String(intent.text.prefix(128)))
        if words.isEmpty && (!trimmed.isEmpty || passages) { return [] }

        let available = passages
            ? "a.risk = 'general' AND a.record_type = 'article' AND a.category_id != 'stories'"
            : "(a.risk = 'general' OR a.record_type = 'directory')"
        let howTo = Self.isHowToQuery(trimmed)
        let orderClause = howTo
            ? """
                ORDER BY CASE WHEN s.license = 'Bi-Tech Özgün Rehber (uzman onaylı değildir)' THEN 0 ELSE 1 END,
                         CASE WHEN chunks_fts.title = ?3 THEN 0 ELSE 1 END,
                         CASE WHEN c.section = ?4 THEN 0 ELSE 1 END,
                         bm25(chunks_fts, 5.0, 3.0, 1.0, 0.1), a.id, c.ordinal
                """
            : """
                ORDER BY CASE WHEN chunks_fts.title = ?3 THEN 0 ELSE 1 END,
                         CASE WHEN c.section = ?4 THEN 0 ELSE 1 END,
                         bm25(chunks_fts, 5.0, 3.0, 1.0, 0.1), a.id, c.ordinal
                """
        let sourceLink = """
            CASE WHEN s.revision_url LIKE 'urn:bitech:guide:%'
                      AND s.source_url != 'https://github.com/Sopwit/Bi-Tech'
                 THEN s.source_url ELSE s.revision_url END
            """
        let sql: String
        if words.isEmpty {
            sql = """
                SELECT a.id, a.title, a.body, s.publisher, s.revision, \(sourceLink),
                       COALESCE(parent.name || ' / ', '') || category.name, s.license, NULL, NULL, NULL,
                       s.license_url, s.history_url, s.authors, s.updated_at, s.retrieved_at, s.changes, a.record_type,
                       a.category_id
                FROM articles a
                JOIN sources s ON s.id = a.source_id
                JOIN categories category ON category.id = a.category_id
                LEFT JOIN categories parent ON parent.id = category.parent_id
                WHERE \(available) AND a.review_status = 'editorial'
                  AND (?1 IS NULL OR category.id = ?1 OR category.parent_id = ?1)
                  AND (?2 IS NULL OR a.id = ?2)
                ORDER BY CASE a.record_type WHEN 'directory' THEN 0 ELSE 1 END, a.id LIMIT 1000
                """
        } else {
            sql = """
                SELECT a.id, a.title, \(passages ? "c.body" : "a.body"), s.publisher, s.revision, \(sourceLink),
                       COALESCE(parent.name || ' / ', '') || category.name, s.license, c.id, c.section, c.ordinal,
                       s.license_url, s.history_url, s.authors, s.updated_at, s.retrieved_at, s.changes, a.record_type,
                       a.category_id
                FROM chunks_fts JOIN chunks c ON c.id = chunks_fts.rowid
                JOIN articles a ON a.id = c.article_id
                JOIN sources s ON s.id = a.source_id
                JOIN categories category ON category.id = a.category_id
                LEFT JOIN categories parent ON parent.id = category.parent_id
                WHERE chunks_fts MATCH ?2 AND \(available) AND a.review_status = 'editorial'
                  AND (?1 IS NULL OR category.id = ?1 OR category.parent_id = ?1)
                \(orderClause)
                """
        }

        let terms = Array(words.prefix(12))
        if terms.isEmpty {
            return try runSearch(database: database, sql: sql, categoryID: categoryID, expression: nil, normalizedQuery: nil, passages: passages, hasWords: false, articleID: articleID)
        }

        let normalizedQuery = terms.joined(separator: " ")
        let strict = terms.map { "\"\($0)\"" }.joined(separator: " AND ")
        let exactMatches = try runSearch(database: database, sql: sql, categoryID: categoryID, expression: strict, normalizedQuery: normalizedQuery, passages: passages, hasWords: true, preferredSection: intent.headings.first)
        if !exactMatches.isEmpty { return exactMatches }

        // Expand Turkish stems and everyday synonyms inside each concept group.
        // Answers require all concept groups (AND); browsing ranks partial hits by overlap.
        let groups = terms.map { term in
            "(" + Self.termVariants(for: term, passages: passages).joined(separator: " OR ") + ")"
        }
        let relaxed = groups.joined(separator: passages ? " AND " : " OR ")
        let matches = try runSearch(database: database, sql: sql, categoryID: categoryID, expression: relaxed, normalizedQuery: normalizedQuery, passages: passages, hasWords: true, preferredSection: intent.headings.first)
        return passages ? matches : Self.filterByTermOverlap(matches, terms: terms)
    }

    private func runSearch(
        database: OpaquePointer,
        sql: String,
        categoryID: String?,
        expression: String?,
        normalizedQuery: String?,
        passages: Bool,
        hasWords: Bool,
        articleID: Int64? = nil,
        preferredSection: String? = nil
    ) throws -> [Article] {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StoreError.queryFailed
        }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        if let categoryID,
           sqlite3_bind_text(statement, 1, categoryID, -1, transient) != SQLITE_OK {
            throw StoreError.queryFailed
        }

        if let expression, let normalizedQuery {
            guard sqlite3_bind_text(statement, 2, expression, -1, transient) == SQLITE_OK,
                  sqlite3_bind_text(statement, 3, normalizedQuery, -1, transient) == SQLITE_OK else {
                throw StoreError.queryFailed
            }
        }
        if let articleID, sqlite3_bind_int64(statement, 2, articleID) != SQLITE_OK {
            throw StoreError.queryFailed
        }
        if let preferredSection,
           sqlite3_bind_text(statement, 4, preferredSection, -1, transient) != SQLITE_OK {
            throw StoreError.queryFailed
        }

        func column(_ index: Int32) -> String {
            guard let bytes = sqlite3_column_text(statement, index) else { return "" }
            return String(cString: bytes)
        }

        var articles: [Article] = []
        var seenArticles: Set<Int64> = []
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            try Task.checkCancellation()
            let articleID = sqlite3_column_int64(statement, 0)
            if !passages && !seenArticles.insert(articleID).inserted {
                result = sqlite3_step(statement)
                continue
            }
            let evidence: PassageEvidence? = passages ? PassageEvidence(
                id: sqlite3_column_int64(statement, 8),
                section: column(9),
                ordinal: Int(sqlite3_column_int64(statement, 10))
            ) : nil
            articles.append(Article(
                articleID: articleID,
                passage: evidence,
                title: column(1),
                text: column(2),
                source: column(3),
                revision: column(4),
                sourceURL: URL(string: column(5)),
                category: column(6),
                license: column(7),
                licenseURL: sqlite3_column_type(statement, 11) == SQLITE_NULL ? nil : URL(string: column(11)),
                sourceHistoryURL: sqlite3_column_type(statement, 12) == SQLITE_NULL ? nil : URL(string: column(12)),
                authors: column(13),
                sourceUpdatedAt: column(14),
                sourceRetrievedAt: sqlite3_column_type(statement, 15) == SQLITE_NULL ? nil : column(15),
                sourceChanges: column(16),
                isSourceDirectory: column(17) == "directory",
                categoryID: column(18)
            ))
            if passages && articles.count == 5 { return articles }
            if !passages && hasWords && articles.count == 20 { return articles }
            result = sqlite3_step(statement)
        }
        guard result == SQLITE_DONE else { throw StoreError.queryFailed }
        return articles
    }

    func verifiedClaims(for sources: [Article], query: String) throws -> [GroundedClaim]? {
        let database = try openDatabase()
        let sql = "SELECT body, sha256, section, ordinal FROM chunks WHERE id = ?1 AND article_id = ?2"
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StoreError.queryFailed
        }

        let queryWords = Set(Self.searchWords(in: String(query.prefix(128))))
        var claims: [GroundedClaim] = []
        var seenText: Set<String> = []
        for source in sources {
            try Task.checkCancellation()
            let hasAllowedSourceURL = source.sourceURL?.scheme == "https"
                || (source.sourceURL?.scheme == "urn"
                    && source.license == "Bi-Tech Özgün Rehber (uzman onaylı değildir)")
            guard !source.isSourceDirectory, let passage = source.passage, hasAllowedSourceURL,
                  sqlite3_reset(statement) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 1, passage.id) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 2, source.articleID) == SQLITE_OK else { continue }

            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { continue }
            guard result == SQLITE_ROW else { throw StoreError.queryFailed }
            guard let body = sqlite3_column_text(statement, 0),
                  let hash = sqlite3_column_text(statement, 1),
                  let section = sqlite3_column_text(statement, 2) else { continue }
            let authoritativeText = String(cString: body)
            let digest = SHA256.hash(data: Data(authoritativeText.utf8))
                .map { String(format: "%02x", $0) }.joined()
            guard authoritativeText.utf8.elementsEqual(source.text.utf8),
                  digest == String(cString: hash), passage.section == String(cString: section),
                  passage.ordinal == Int(sqlite3_column_int64(statement, 3)),
                  let claim = Self.extractClaim(from: authoritativeText, queryWords: queryWords),
                  authoritativeText.range(of: claim, options: .literal) != nil else { continue }
            if seenText.insert(claim).inserted {
                claims.append(GroundedClaim(text: claim, source: source))
            }
        }
        return claims.isEmpty ? nil : claims
    }

    private static func extractClaim(from text: String, queryWords: Set<Substring>) -> String? {
        let paragraphs = text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard var paragraph = paragraphs.first else { return nil }
        var bestScore = queryWords.intersection(searchWords(in: paragraph)).count
        for candidate in paragraphs.dropFirst() {
            let score = queryWords.intersection(searchWords(in: candidate)).count
            if score > bestScore {
                paragraph = candidate
                bestScore = score
            }
        }
        if paragraph.count <= 760 { return paragraph }

        // Keep a contiguous span of whole sentences so quantities, units and
        // qualifiers remain exactly as written in the local passage.
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = paragraph
        tokenizer.setLanguage(.turkish)
        var end = paragraph.startIndex
        tokenizer.enumerateTokens(in: paragraph.startIndex..<paragraph.endIndex) { sentence, _ in
            guard paragraph.distance(from: paragraph.startIndex, to: sentence.upperBound) <= 760 else {
                return false
            }
            end = sentence.upperBound
            return true
        }
        if end != paragraph.startIndex {
            return String(paragraph[..<end])
        }
        let capped = paragraph.prefix(760)
        if let lastSpace = capped.lastIndex(of: " "), lastSpace > capped.startIndex {
            return String(capped[..<lastSpace])
        }
        return String(capped)
    }
}
