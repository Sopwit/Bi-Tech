import Foundation
import SQLite3
@testable import BiTech

enum TestSupport {
    enum SupportError: Error {
        case missingDatabase, missingCases, sqlite(String)
    }

    static func bundledDatabaseURL() throws -> URL {
        if let url = Bundle.main.url(forResource: "knowledge", withExtension: "db") {
            return url
        }
        let local = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("BiTech/knowledge.db")
        guard FileManager.default.fileExists(atPath: local.path) else {
            throw SupportError.missingDatabase
        }
        return local
    }

    static func retrievalCasesURL(in bundle: Bundle) throws -> URL {
        if let url = bundle.url(forResource: "retrieval-cases", withExtension: "tsv") {
            return url
        }
        let local = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("tools/retrieval-cases.tsv")
        guard FileManager.default.fileExists(atPath: local.path) else {
            throw SupportError.missingCases
        }
        return local
    }

    static func copyDatabaseToTemporaryFile() throws -> URL {
        let source = try bundledDatabaseURL()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BiTechTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent("knowledge.db")
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    static func removeTemporaryDatabase(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    static func withDatabase<T>(_ url: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        var database: OpaquePointer?
        guard sqlite3_open(url.path, &database) == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw SupportError.sqlite("open failed")
        }
        defer { sqlite3_close(database) }
        return try body(database)
    }

    static func execute(_ sql: String, on url: URL) throws {
        try withDatabase(url) { database in
            var error: UnsafeMutablePointer<CChar>?
            let result = sqlite3_exec(database, sql, nil, nil, &error)
            guard result == SQLITE_OK else {
                let message = error.map { String(cString: $0) } ?? "sqlite error \(result)"
                sqlite3_free(error)
                throw SupportError.sqlite(message)
            }
        }
    }

    static func scalarInt(_ sql: String, on url: URL) throws -> Int64 {
        try withDatabase(url) { database in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else {
                throw SupportError.sqlite("prepare failed")
            }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw SupportError.sqlite("query returned no rows")
            }
            return sqlite3_column_int64(statement, 0)
        }
    }

    static func scalarText(_ sql: String, on url: URL) throws -> String {
        try withDatabase(url) { database in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else {
                throw SupportError.sqlite("prepare failed")
            }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw SupportError.sqlite("query returned no rows")
            }
            return sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
        }
    }

    static func dateString(daysFromNow: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let date = Calendar(identifier: .gregorian).date(
            byAdding: .day, value: daysFromNow, to: Date()
        ) ?? Date()
        return formatter.string(from: date)
    }

    static func insertEmergencyCard(
        into url: URL,
        topic: String,
        region: String,
        reviewedAt: String? = nil,
        expiresAt: String? = nil,
        reviewStatus: String = "approved",
        reviewer: String = "Uzman değerlendirici",
        approvedText: String = "Onaylı acil durum yönergesi."
    ) throws {
        try withDatabase(url) { database in
            let sql = """
                INSERT INTO emergency_cards (
                    topic, language, region, approved_text, source, source_url,
                    source_revision, license, reviewer, reviewed_at, expires_at, review_status
                ) VALUES (?, 'tr', ?, ?, 'AFAD', 'https://www.afad.gov.tr/afetplanim', '2026-01',
                          'CC BY-SA 4.0', ?, ?, ?, ?)
                """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else {
                throw SupportError.sqlite("prepare failed")
            }
            defer { sqlite3_finalize(statement) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            let values = [
                topic, region, approvedText, reviewer,
                reviewedAt ?? dateString(daysFromNow: -1),
                expiresAt ?? dateString(daysFromNow: 30), reviewStatus,
            ]
            for (offset, value) in values.enumerated() {
                guard sqlite3_bind_text(
                    statement, Int32(offset + 1), value, -1, transient
                ) == SQLITE_OK else {
                    throw SupportError.sqlite("bind failed")
                }
            }
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SupportError.sqlite("insert failed")
            }
        }
    }
}
