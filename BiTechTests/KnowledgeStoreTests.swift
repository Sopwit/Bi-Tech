import CryptoKit
import Foundation
import SQLite3
import XCTest
@testable import BiTech

final class KnowledgeStoreTests: XCTestCase {
    func testBundledDatabaseIntegritySchemaAndCounts() throws {
        let url = try TestSupport.bundledDatabaseURL()
        XCTAssertEqual(try TestSupport.scalarText("PRAGMA integrity_check", on: url), "ok")
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM categories WHERE parent_id IS NULL", on: url
        ), 9)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM articles WHERE record_type = 'article'", on: url
        ), 570)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM articles WHERE record_type = 'directory'", on: url
        ), 8)
        XCTAssertEqual(try TestSupport.scalarInt("SELECT count(*) FROM articles", on: url), 578)
        let chunkCount = try TestSupport.scalarInt("SELECT count(*) FROM chunks", on: url)
        XCTAssertEqual(chunkCount, try TestSupport.scalarInt(
            "SELECT CAST(value AS INTEGER) FROM db_metadata WHERE key = 'chunk_count'", on: url
        ))
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM chunks WHERE section NOT IN ('Bi-Tech örneği', 'Bi-Tech uygulama notu')", on: url
        ), 881)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM chunks_fts f JOIN chunks c ON c.id = f.rowid WHERE c.section IN ('Bi-Tech örneği', 'Bi-Tech uygulama notu')",
            on: url
        ), 0)
        XCTAssertEqual(try TestSupport.scalarInt("SELECT count(*) FROM chunks_fts", on: url), 844)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM chunks_fts f JOIN chunks c ON c.id = f.rowid JOIN articles a ON a.id = c.article_id WHERE a.category_id = 'stories'",
            on: url
        ), 0)
        XCTAssertEqual(try TestSupport.scalarInt("SELECT count(*) FROM sources", on: url), 549)
        XCTAssertEqual(try TestSupport.scalarInt("SELECT count(*) FROM emergency_cards", on: url), 0)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM chunks WHERE length(trim(body)) = 0", on: url
        ), 0)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM chunks c LEFT JOIN articles a ON a.id = c.article_id WHERE a.id IS NULL",
            on: url
        ), 0)
        XCTAssertEqual(try TestSupport.scalarInt(
            "SELECT count(*) FROM articles WHERE review_status != 'editorial'", on: url
        ), 0)

        try TestSupport.withDatabase(url) { database in
            var statement: OpaquePointer?
            XCTAssertEqual(
                sqlite3_prepare_v2(database, "SELECT body, sha256 FROM chunks", -1, &statement, nil),
                SQLITE_OK
            )
            defer { sqlite3_finalize(statement) }
            var count = 0
            while sqlite3_step(statement) == SQLITE_ROW {
                let body = sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
                let stored = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
                let digest = SHA256.hash(data: Data(body.utf8))
                    .map { String(format: "%02x", $0) }.joined()
                XCTAssertEqual(digest, stored)
                XCTAssertFalse(body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                count += 1
            }
            XCTAssertEqual(Int64(count), chunkCount)
        }
    }

    func testCategoriesCoverEntirePackage() async throws {
        let categories = try await KnowledgeStore.shared.categories()
        let roots = categories.filter { $0.parentID == nil }
        XCTAssertEqual(roots.count, 9)
        XCTAssertEqual(roots.reduce(0) { $0 + $1.articleCount }, 578)
        XCTAssertEqual(categories.count, 22)
        XCTAssertEqual(categories.first { $0.id == "biology-cell" }?.articleCount, 4)
        XCTAssertEqual(categories.first { $0.id == "physics-motion" }?.articleCount, 15)
        XCTAssertEqual(categories.first { $0.id == "navigation" }?.parentID, "survival")
    }

    func testSearchRankingCategoryFiltersAndDirectories() async throws {
        let store = KnowledgeStore.shared
        let pusula = try await store.search("Pusula nedir?")
        XCTAssertEqual(pusula.first?.title, "Pusula")
        XCTAssertEqual(pusula.first?.license, "CC BY-SA 4.0")
        XCTAssertEqual(pusula.first?.sourceURL?.scheme, "https")
        XCTAssertFalse(pusula.first?.isSourceDirectory ?? true)

        let ivme = try await store.search("İvme nedir?")
        XCTAssertEqual(ivme.first?.title, "İvme")

        let passageResults = try await store.searchPassages("KALDIRMA KUVVETİ", categoryID: nil)
        XCTAssertEqual(passageResults.first?.title, "Kaldırma kuvveti")
        XCTAssertNotNil(passageResults.first?.passage)
        XCTAssertLessThanOrEqual(passageResults.count, 5)

        let biology = try await store.searchPassages("Fotosentez", categoryID: "biology-cell")
        XCTAssertEqual(biology.first?.title, "Fotosentez")
        let wrongCategory = try await store.searchPassages("Fotosentez", categoryID: "radio")
        XCTAssertTrue(wrongCategory.isEmpty)

        let emptyPassages = try await store.searchPassages("", categoryID: nil)
        XCTAssertTrue(emptyPassages.isEmpty)
        let allEntries = try await store.search("", categoryID: nil)
        XCTAssertEqual(allEntries.count, 578)
        XCTAssertTrue(allEntries.prefix(8).allSatisfy(\.isSourceDirectory))

        let libraryMatches = try await store.search("İlk yardım", categoryID: nil)
        XCTAssertTrue(libraryMatches.contains { $0.isSourceDirectory })
        let ragMatches = try await store.searchPassages("İlk yardım", categoryID: nil)
        XCTAssertFalse(ragMatches.isEmpty)
        XCTAssertTrue(ragMatches.allSatisfy {
            !$0.isSourceDirectory && $0.license != "Kaynak metni pakete alınmadı"
        })
    }

    func testReadingShelfFindsStoriesWithoutAddingThemToRAG() async throws {
        let store = KnowledgeStore.shared
        let entries = try await store.search("", categoryID: Article.readingCategoryID)
        XCTAssertEqual(entries.count, 11)
        XCTAssertTrue(entries.allSatisfy(\.isReadingEntry))
        XCTAssertTrue(entries.allSatisfy { $0.text.split(whereSeparator: \.isWhitespace).count >= 300 })
        let matches = entries.matchingReadingTitles("  karanlıkta  ")
        XCTAssertEqual(matches.map(\.readingTitle), ["Karanlıkta bir fener"])
        let storyText = try XCTUnwrap(matches.first?.text)
        let normalizedQuotes = storyText
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "„", with: "\"")
            .replacingOccurrences(of: "«", with: "\"")
            .replacingOccurrences(of: "»", with: "\"")
        XCTAssertTrue(normalizedQuotes.contains("\"Şimdi ne yapacağız?\""))
        XCTAssertEqual(entries.matchingReadingTitles("bilim yazısı").map(\.readingTitle), ["Pencerenin önündeki gölge"])
        XCTAssertTrue(entries.matchingReadingTitles("eşleşmeyen başlık").isEmpty)

        let passages = try await store.searchPassages("Karanlıkta bir fener", categoryID: Article.readingCategoryID)
        XCTAssertTrue(passages.isEmpty)
    }

    func testAllLabeledRetrievalCasesPassThroughStore() async throws {
        let url = try TestSupport.retrievalCasesURL(in: Bundle(for: KnowledgeStoreTests.self))
        let lines = try String(contentsOf: url, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
        XCTAssertEqual(lines.first, "query\texpected_titles")
        let caseLines = lines.dropFirst()
        XCTAssertFalse(caseLines.isEmpty, "retrieval-cases.tsv must contain at least one test case")

        let store = KnowledgeStore.shared
        for (index, line) in caseLines.enumerated() {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            let rawQuery = fields.first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? "<missing>"
            XCTAssertEqual(
                fields.count, 2,
                "Malformed retrieval case at row \(index + 2) for query '\(rawQuery)': \(line)"
            )
            guard fields.count == 2 else { continue }
            let query = String(fields[0]).trimmingCharacters(in: .whitespaces)
            XCTAssertFalse(query.isEmpty, "Empty query at row \(index + 2): \(line)")
            guard !query.isEmpty else { continue }
            let expectedRaw = String(fields[1]).trimmingCharacters(in: .whitespaces)
            XCTAssertFalse(expectedRaw.isEmpty, "Empty expected_titles for query '\(query)' at row \(index + 2)")
            let expected = expectedRaw.split(separator: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && $0 != "-" }
            let found = try await store.searchPassages(query, categoryID: nil)
            if expected.isEmpty {
                XCTAssertTrue(found.isEmpty, "Expected no match for '\(query)', got \(found.map(\.title))")
            } else {
                XCTAssertTrue(
                    found.first.map { expected.contains($0.title) } ?? false,
                    "Expected \(expected) for '\(query)', got \(found.first?.title ?? "no match")"
                )
            }
        }
    }

    func testApprovedEmergencyCardsFilterInvalidAndExpiredRows() async throws {
        let temporary = try TestSupport.copyDatabaseToTemporaryFile()
        defer { TestSupport.removeTemporaryDatabase(temporary) }

        try TestSupport.insertEmergencyCard(
            into: temporary, topic: "Deprem kartı", region: "TR"
        )
        try TestSupport.insertEmergencyCard(
            into: temporary, topic: "Süresi dolmuş", region: "TR",
            reviewedAt: TestSupport.dateString(daysFromNow: -30),
            expiresAt: TestSupport.dateString(daysFromNow: -1)
        )
        try TestSupport.insertEmergencyCard(
            into: temporary, topic: "Taslak", region: "TR", reviewStatus: "draft"
        )
        try TestSupport.insertEmergencyCard(
            into: temporary, topic: "İnceleyensiz", region: "TR", reviewer: "   "
        )

        let store = KnowledgeStore(databasePath: temporary.path)
        let cards = try await store.approvedEmergencyCards(region: "TR")
        XCTAssertEqual(cards.map(\.topic), ["Deprem kartı"])
        let otherRegion = try await store.approvedEmergencyCards(region: "US")
        XCTAssertTrue(otherRegion.isEmpty)
    }

    func testVerifiedClaimsReturnAuthoritativePassageText() async throws {
        let store = KnowledgeStore.shared
        let passages = try await store.searchPassages("Pusula nedir?", categoryID: nil)
        let sources = Array(passages.filter { $0.license == "CC BY-SA 4.0" }.prefix(3))
        let claims = try await store.verifiedClaims(for: sources, query: "Pusula nedir?")
        XCTAssertNotNil(claims)
        XCTAssertFalse(claims?.isEmpty ?? true)
        for claim in claims ?? [] {
            XCTAssertNotNil(claim.source.text.range(of: claim.text))
            XCTAssertEqual(claim.source.sourceURL?.scheme, "https")
        }

        let directoryMatch = try await store.search("İlk yardım", categoryID: nil)
        let directory = try XCTUnwrap(directoryMatch.first { $0.isSourceDirectory })
        let directoryClaims = try await store.verifiedClaims(for: [directory], query: "İlk yardım")
        XCTAssertNil(directoryClaims)
    }

    func testVerifiedClaimsRejectTamperedHashWrongPassageAndWrongArticle() async throws {
        let temporary = try TestSupport.copyDatabaseToTemporaryFile()
        defer { TestSupport.removeTemporaryDatabase(temporary) }

        let targetChunkID = try TestSupport.scalarInt(
            """
            SELECT c.id FROM chunks c JOIN articles a ON a.id = c.article_id
            WHERE a.title = 'Pusula' ORDER BY c.ordinal LIMIT 1
            """,
            on: temporary
        )
        let store = KnowledgeStore.shared
        let cleanPassages = try await store.searchPassages("Pusula nedir?", categoryID: nil)
        let targetSource = try XCTUnwrap(
            cleanPassages.first { $0.passage?.id == targetChunkID },
            "Expected passage id \(targetChunkID) for 'Pusula' in clean search results"
        )
        let cleanClaims = try await store.verifiedClaims(for: [targetSource], query: "Pusula nedir?")
        XCTAssertNotNil(cleanClaims, "Unmodified passage id \(targetChunkID) must be accepted on clean database")

        try TestSupport.execute(
            "UPDATE chunks SET body = body || ' Değiştirildi.' WHERE id = \(targetChunkID)",
            on: temporary
        )
        let tamperedStore = KnowledgeStore(databasePath: temporary.path)
        let tamperedPassages = try await tamperedStore.searchPassages("Pusula nedir?", categoryID: nil)
        let tamperedTarget = try XCTUnwrap(
            tamperedPassages.first { $0.passage?.id == targetChunkID },
            "Expected tampered passage id \(targetChunkID) in search results"
        )
        let tamperedClaims = try await tamperedStore.verifiedClaims(
            for: [tamperedTarget], query: "Pusula nedir?"
        )
        XCTAssertNil(tamperedClaims, "Tampered passage id \(targetChunkID) must be rejected")

        let wrongPassage = replacing(
            targetSource, passage: PassageEvidence(
                id: 999_999,
                section: targetSource.passage?.section ?? "",
                ordinal: targetSource.passage?.ordinal ?? 0
            )
        )
        let wrongPassageClaims = try await store.verifiedClaims(for: [wrongPassage], query: "Pusula nedir?")
        XCTAssertNil(wrongPassageClaims)

        let wrongArticle = replacing(targetSource, articleID: targetSource.articleID + 10_000)
        let wrongArticleClaims = try await store.verifiedClaims(for: [wrongArticle], query: "Pusula nedir?")
        XCTAssertNil(wrongArticleClaims)
    }

    private func replacing(
        _ article: Article,
        articleID: Int64? = nil,
        passage: PassageEvidence? = nil
    ) -> Article {
        Article(
            articleID: articleID ?? article.articleID,
            passage: passage ?? article.passage,
            title: article.title,
            text: article.text,
            source: article.source,
            revision: article.revision,
            sourceURL: article.sourceURL,
            category: article.category,
            license: article.license,
            licenseURL: article.licenseURL,
            sourceHistoryURL: article.sourceHistoryURL,
            authors: article.authors,
            sourceUpdatedAt: article.sourceUpdatedAt,
            sourceRetrievedAt: article.sourceRetrievedAt,
            sourceChanges: article.sourceChanges,
            isSourceDirectory: article.isSourceDirectory
        )
    }
}
