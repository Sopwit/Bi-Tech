import CryptoKit
import Foundation
import XCTest
@testable import BiTech

final class ModelAndEngineTests: XCTestCase {
    private func makeTempFile(data: Data, ext: String = "gguf") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("bitech-\(UUID().uuidString).\(ext)")
        try data.write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testInstallRejectsInvalidHash() async throws {
        let storage = ModelStorage()
        let url = try makeTempFile(data: Data("GGUF".utf8) + Data(repeating: 0, count: 64))
        do {
            _ = try await storage.install(url, expectedHash: "kisa-hash")
            XCTFail("Expected invalidHash")
        } catch ModelStorage.ImportError.invalidHash {
            // expected
        }
    }

    func testInstallRejectsNonGGUFMagic() async throws {
        let storage = ModelStorage()
        let data = Data("NOPE".utf8) + Data(repeating: 1, count: 64)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let url = try makeTempFile(data: data)
        do {
            _ = try await storage.install(url, expectedHash: hash)
            XCTFail("Expected invalidFile")
        } catch ModelStorage.ImportError.invalidFile {
            // expected
        }
    }

    func testInstallRejectsHashMismatch() async throws {
        let storage = ModelStorage()
        let data = Data("GGUF".utf8) + Data(repeating: 2, count: 64)
        let wrongHash = String(repeating: "a", count: 64)
        let url = try makeTempFile(data: data)
        do {
            _ = try await storage.install(url, expectedHash: wrongHash)
            XCTFail("Expected hashMismatch")
        } catch ModelStorage.ImportError.hashMismatch {
            // expected
        }
    }

    func testCitedClaimsNormalizesDecimalCommaAndDot() {
        let article = Article(
            articleID: 1, passage: PassageEvidence(id: 1, section: "Test", ordinal: 1),
            title: "Test", text: "Süre 1,5 dakikadır.", source: "Vikipedi",
            revision: "1", sourceURL: URL(string: "https://tr.wikipedia.org/wiki/Test"),
            category: "Test", license: "CC BY-SA 4.0", licenseURL: nil, sourceHistoryURL: nil,
            authors: "Yazar", sourceUpdatedAt: "2026-01-01", sourceRetrievedAt: nil,
            sourceChanges: "", isSourceDirectory: false
        )
        let evidence = [GroundedClaim(text: "Süre 1,5 dakikadır.", source: article, excerpt: "Süre 1,5 dakikadır.")]
        let parsed = InferenceEngine.citedClaims("1|Ölçülen süre 1.5 dakikadır.", evidence: evidence)
        XCTAssertEqual(parsed?.count, 1)
    }

    func testCitedClaimsRejectsNewTurkishNumberWord() {
        let article = Article(
            articleID: 2, passage: PassageEvidence(id: 2, section: "Test", ordinal: 1),
            title: "Test", text: "Pusula yön gösterir.", source: "Vikipedi",
            revision: "1", sourceURL: URL(string: "https://tr.wikipedia.org/wiki/Test"),
            category: "Test", license: "CC BY-SA 4.0", licenseURL: nil, sourceHistoryURL: nil,
            authors: "Yazar", sourceUpdatedAt: "2026-01-01", sourceRetrievedAt: nil,
            sourceChanges: "", isSourceDirectory: false
        )
        let evidence = [GroundedClaim(text: "Pusula yön gösterir.", source: article, excerpt: "Pusula yön gösterir.")]
        let parsed = InferenceEngine.citedClaims("1|Pusula üç ayrı yön gösterir.", evidence: evidence)
        XCTAssertNil(parsed)
    }
}
