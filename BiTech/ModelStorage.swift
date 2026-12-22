import CryptoKit
import Foundation

struct InstalledModel: Sendable {
    let bytes: Int64
    let sha256: String
}

enum ModelPreset: String, CaseIterable, Identifiable, Sendable {
    case qwen3_1_7B
    case qwen3_0_6B

    var id: String { rawValue }

    var title: String {
        switch self {
        case .qwen3_1_7B: "Qwen3 1.7B Q4_K_M"
        case .qwen3_0_6B: "Qwen3 0.6B Q4_K_M"
        }
    }

    var subtitle: String {
        switch self {
        case .qwen3_1_7B: "Önerilen · Daha detaylı Türkçe (~1,03 GB)"
        case .qwen3_0_6B: "Hafif ve hızlı · Düşük depolama (~462 MB)"
        }
    }

    var downloadURL: URL {
        switch self {
        case .qwen3_1_7B:
            URL(string: "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf")!
        case .qwen3_0_6B:
            URL(string: "https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/resolve/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf")!
        }
    }

    var bytes: Int64 {
        switch self {
        case .qwen3_1_7B: 1_107_409_472
        case .qwen3_0_6B: 484_220_320
        }
    }

    var sha256: String {
        switch self {
        case .qwen3_1_7B: "b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897"
        case .qwen3_0_6B: "9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14"
        }
    }
}

actor ModelStorage {
    static let shared = ModelStorage()
    static let recommendedURL = ModelPreset.qwen3_1_7B.downloadURL
    static let recommendedSHA256 = ModelPreset.qwen3_1_7B.sha256
    static let recommendedBytes = Int(ModelPreset.qwen3_1_7B.bytes)
    static let legacy06BSHA256 = ModelPreset.qwen3_0_6B.sha256
    private static let legacy06BBytes = Int(ModelPreset.qwen3_0_6B.bytes)

    static let stateChangedNotification = Notification.Name("BiTechModelStorageStateChanged")

    enum SelectionError: Error { case missingModel }

    enum ImportError: LocalizedError {
        case invalidHash, invalidFile, insufficientSpace, changedFile, hashMismatch

        var errorDescription: String? {
            switch self {
            case .invalidHash: "Kaynağınızın 64 karakterli SHA-256 değerini girin."
            case .invalidFile: "Geçerli bir GGUF dosyası seçin."
            case .insufficientSpace: "Modeli aktarmak için yeterli boş alan yok."
            case .changedFile: "Dosya aktarım sırasında değişti."
            case .hashMismatch: "Dosya, beklenen SHA-256 değeriyle eşleşmiyor."
            }
        }
    }

    private func directory() throws -> URL {
        var directory = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        ).appendingPathComponent("BiTech/Models", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    func installedBytes() throws -> Int64? {
        let url = try directory().appendingPathComponent("active.gguf")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try url.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init)
    }

    func verifyInstalledModel(expectedHash: String? = nil) throws -> InstalledModel {
        NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": true])
        defer {
            NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": false])
        }
        let url = try directory().appendingPathComponent("active.gguf")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SelectionError.missingModel
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let magic = try handle.read(upToCount: 4), magic == Data("GGUF".utf8) else {
            throw ImportError.invalidFile
        }
        var hash = SHA256()
        hash.update(data: magic)
        var bytes: Int64 = 4
        while let block = try handle.read(upToCount: 1 << 20), !block.isEmpty {
            try Task.checkCancellation()
            hash.update(data: block)
            bytes += Int64(block.count)
        }
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        if let expectedHash {
            let normalized = expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if normalized.count == 64 && digest != normalized {
                throw ImportError.hashMismatch
            }
        }
        return InstalledModel(bytes: bytes, sha256: digest)
    }

    func generateAnswer(
        query: String,
        evidence: [GroundedClaim],
        history: String? = nil
    ) throws -> [GroundedClaim]? {
        let url = try directory().appendingPathComponent("active.gguf")
        guard FileManager.default.fileExists(atPath: url.path) else { throw SelectionError.missingModel }
        return try InferenceEngine.generateAnswer(modelURL: url, query: query, evidence: evidence, history: history)
    }

    func generateOpenAnswer(
        query: String,
        context: [Article] = [],
        history: String? = nil,
        onPartial: (@Sendable (String) -> Void)? = nil
    ) throws -> String? {
        let url = try directory().appendingPathComponent("active.gguf")
        guard FileManager.default.fileExists(atPath: url.path) else { throw SelectionError.missingModel }
        return try InferenceEngine.generateOpenAnswer(
            modelURL: url,
            query: query,
            context: context,
            history: history,
            onPartial: onPartial
        )
    }

    func downloadRecommended(onProgress: @escaping @Sendable (Double) -> Void) async throws -> InstalledModel {
        try await download(preset: .qwen3_1_7B, onProgress: onProgress)
    }

    func download(preset: ModelPreset, onProgress: @escaping @Sendable (Double) -> Void) async throws -> InstalledModel {
        NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": true])
        defer {
            NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": false])
        }

        let directory = try directory()
        let partialURL = directory.appendingPathComponent("\(preset.rawValue).partial")
        let manager = FileManager.default
        var existingBytes: Int64 = (try? partialURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        if existingBytes > preset.bytes {
            try? manager.removeItem(at: partialURL)
            existingBytes = 0
        }
        let remainingBytes = max(0, preset.bytes - existingBytes)

        let capacity = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = capacity.volumeAvailableCapacityForImportantUsage,
           available < remainingBytes + preset.bytes {
            throw ImportError.insufficientSpace
        }

        // Already fully downloaded to partial file? Verify and activate directly.
        if existingBytes == preset.bytes {
            do {
                let installed = try install(partialURL, expectedHash: preset.sha256)
                try? manager.removeItem(at: partialURL)
                return installed
            } catch {
                try? manager.removeItem(at: partialURL)
                throw error
            }
        }

        final class ResumableDownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
            let partialURL: URL
            let expectedBytes: Int64
            let onProgress: @Sendable (Double) -> Void
            var existingBytes: Int64
            var handle: FileHandle?
            var continuation: CheckedContinuation<Void, Error>?
            var completed = false

            init(
                partialURL: URL,
                existingBytes: Int64,
                expectedBytes: Int64,
                onProgress: @escaping @Sendable (Double) -> Void
            ) {
                self.partialURL = partialURL
                self.existingBytes = existingBytes
                self.expectedBytes = expectedBytes
                self.onProgress = onProgress
            }

            func finish(_ result: Result<Void, Error>) {
                try? handle?.close()
                handle = nil
                guard !completed else { return }
                completed = true
                continuation?.resume(with: result)
            }

            func urlSession(
                _ session: URLSession,
                dataTask: URLSessionDataTask,
                didReceive response: URLResponse,
                completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
            ) {
                guard let http = response as? HTTPURLResponse else {
                    finish(.failure(URLError(.badServerResponse)))
                    completionHandler(.cancel)
                    return
                }
                let manager = FileManager.default
                if http.statusCode == 206 {
                    // Verify Content-Range starts at existingBytes before appending.
                    let contentRange = http.value(forHTTPHeaderField: "Content-Range") ?? ""
                    let expectedPrefix = "bytes \(existingBytes)-"
                    guard existingBytes > 0, contentRange.hasPrefix(expectedPrefix) else {
                        try? manager.removeItem(at: partialURL)
                        finish(.failure(URLError(.badServerResponse)))
                        completionHandler(.cancel)
                        return
                    }
                    // Server honored Range header — append to existing .partial file.
                    do {
                        let fh = try FileHandle(forWritingTo: partialURL)
                        try fh.seekToEnd()
                        handle = fh
                        onProgress(min(1.0, max(0.0, Double(existingBytes) / Double(expectedBytes))))
                        completionHandler(.allow)
                    } catch {
                        finish(.failure(error))
                        completionHandler(.cancel)
                    }
                } else if http.statusCode == 200 {
                    // Server sent full body — restart cleanly from byte 0.
                    existingBytes = 0
                    manager.createFile(atPath: partialURL.path, contents: nil)
                    do {
                        handle = try FileHandle(forWritingTo: partialURL)
                        onProgress(0)
                        completionHandler(.allow)
                    } catch {
                        finish(.failure(error))
                        completionHandler(.cancel)
                    }
                } else {
                    finish(.failure(URLError(.badServerResponse)))
                    completionHandler(.cancel)
                }
            }

            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
                do {
                    try handle?.write(contentsOf: data)
                    existingBytes += Int64(data.count)
                    onProgress(min(1.0, max(0.0, Double(existingBytes) / Double(expectedBytes))))
                } catch {
                    dataTask.cancel()
                    finish(.failure(error))
                }
            }

            func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
                if let error {
                    finish(.failure(error))
                } else {
                    finish(.success(()))
                }
            }
        }

        var request = URLRequest(url: preset.downloadURL)
        if existingBytes > 0 {
            request.setValue("bytes=\(existingBytes)-", forHTTPHeaderField: "Range")
        }

        let delegate = ResumableDownloadDelegate(
            partialURL: partialURL,
            existingBytes: existingBytes,
            expectedBytes: preset.bytes,
            onProgress: onProgress
        )
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 7200
        config.allowsExpensiveNetworkAccess = true
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                delegate.continuation = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }

        // Verify size, GGUF header, and SHA-256 before activating; clean up bad partial so retries aren't locked.
        do {
            let installed = try install(partialURL, expectedHash: preset.sha256)
            try? manager.removeItem(at: partialURL)
            return installed
        } catch let error as ImportError {
            try? manager.removeItem(at: partialURL)
            throw error
        }
    }

    func remove() throws {
        NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": true])
        defer {
            NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": false])
        }
        let url = try directory().appendingPathComponent("active.gguf")
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    func install(_ source: URL, expectedHash: String) throws -> InstalledModel {
        NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": true])
        defer {
            NotificationCenter.default.post(name: Self.stateChangedNotification, object: nil, userInfo: ["busy": false])
        }
        let expected = expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard expected.utf8.count == 64, expected.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { throw ImportError.invalidHash }

        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        let properties = try source.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard source.pathExtension.lowercased() == "gguf",
              properties.isRegularFile == true,
              let fileSize = properties.fileSize, fileSize > 24 else { throw ImportError.invalidFile }
        if expected == Self.recommendedSHA256 && fileSize != Self.recommendedBytes {
            throw ImportError.invalidFile
        }
        if expected == Self.legacy06BSHA256 && fileSize != Self.legacy06BBytes {
            throw ImportError.invalidFile
        }

        let directory = try directory()
        let capacity = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = capacity.volumeAvailableCapacityForImportantUsage,
           available < Int64(fileSize) * 2 {
            throw ImportError.insufficientSpace
        }

        let staged = directory.appendingPathComponent(UUID().uuidString)
        let destination = directory.appendingPathComponent("active.gguf")
        let manager = FileManager.default
        guard manager.createFile(atPath: staged.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer { try? manager.removeItem(at: staged) }

        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: staged)
        defer { try? output.close() }
        guard let magic = try input.read(upToCount: 4), magic == Data("GGUF".utf8) else {
            throw ImportError.invalidFile
        }

        var hash = SHA256()
        hash.update(data: magic)
        try output.write(contentsOf: magic)
        var bytes = 4
        while let block = try input.read(upToCount: 1 << 20), !block.isEmpty {
            try Task.checkCancellation()
            guard block.count <= fileSize - bytes else { throw ImportError.changedFile }
            hash.update(data: block)
            try output.write(contentsOf: block)
            bytes += block.count
        }
        guard bytes == fileSize else { throw ImportError.changedFile }
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == expected else { throw ImportError.hashMismatch }
        try output.synchronize()
        try Task.checkCancellation()

        if manager.fileExists(atPath: destination.path) {
            _ = try manager.replaceItemAt(destination, withItemAt: staged)
        } else {
            try manager.moveItem(at: staged, to: destination)
        }
        return InstalledModel(bytes: Int64(bytes), sha256: digest)
    }
}
