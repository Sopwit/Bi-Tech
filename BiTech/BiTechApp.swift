import SwiftUI
import UniformTypeIdentifiers
import UIKit

@main
struct BiTechApp: App {
    @State private var selectedTab = 0
    @AppStorage("localAIEnabled") private var localAIEnabled = true

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack { HomeView(selectedTab: $selectedTab) }
                .tabItem { Label("Ana Sayfa", systemImage: "house") }
                .tag(0)
                NavigationStack { LibraryView() }
                    .tabItem { Label("Kütüphane", systemImage: "books.vertical") }
                    .tag(1)
                NavigationStack { AssistantView(useAI: localAIEnabled) }
                    .tabItem { Label("Asistan", systemImage: "bubble.left") }
                    .tag(2)
                NavigationStack { EmergencyView() }
                .tabItem { Label("Acil Bilgi", systemImage: "cross.case") }
                .tag(3)
                NavigationStack { SettingsView(useAI: $localAIEnabled) }
                    .tabItem { Label("Ayarlar", systemImage: "gearshape") }
                    .tag(4)
            }
            #if DEBUG
            .task {
                guard ProcessInfo.processInfo.environment["BITECH_COMPASS_DIAGNOSTIC"] == "1" else { return }
                do {
                    let answer = try await RAGEngine.answer("Pusula Nedir", useAI: true, categoryID: nil)
                    let sources = answer.claims.map { "\($0.source.title): \($0.text)" }.joined(separator: " | ")
                    let report = "BITECH_RESULT \(answer.kind) \(answer.message) \(sources)\n"
                    FileHandle.standardError.write(Data(report.utf8))
                } catch {
                    FileHandle.standardError.write(Data("BITECH_RESULT cancelled\n".utf8))
                }
            }
            #endif
        }
    }
}

private struct HomeView: View {
    private enum OfflineStatus {
        case checking, ready, empty, unavailable
    }

    @Binding var selectedTab: Int
    @Environment(\.scenePhase) private var scenePhase
    @State private var offlineStatus = OfflineStatus.checking

    var body: some View {
        List {
            Section {
                Button {
                    selectedTab = 3
                } label: {
                    Label("Acil bilgiyi aç", systemImage: "cross.case.fill")
                        .font(.headline)
                        .padding(.vertical, 12)
                }
            }
            Section("Çevrim dışı") {
                switch offlineStatus {
                case .checking:
                    ProgressView("Yerel kütüphane kontrol ediliyor")
                case .ready:
                    Label("Kütüphane çevrim dışı hazır", systemImage: "checkmark.circle")
                case .empty:
                    Label("Yerel kütüphanede içerik yok", systemImage: "books.vertical")
                case .unavailable:
                    Label("Yerel kütüphaneye erişilemiyor", systemImage: "exclamationmark.circle")
                }

                Button {
                    selectedTab = 1
                } label: {
                    Label("Kütüphaneyi aç", systemImage: "books.vertical")
                }
                Button {
                    selectedTab = 2
                } label: {
                    Label("Asistanı aç", systemImage: "bubble.left")
                }
            }
        }
        .navigationTitle("Bi-Tech")
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            offlineStatus = .checking
            do {
                let categories = try await KnowledgeStore.shared.categories()
                try Task.checkCancellation()
                offlineStatus = categories.contains { $0.articleCount > 0 } ? .ready : .empty
            } catch {
                guard !Task.isCancelled else { return }
                offlineStatus = .unavailable
            }
        }
    }
}

private struct EmergencyView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var cards: [EmergencyCard] = []
    @State private var loading = true

    var body: some View {
        Group {
            if loading {
                ProgressView("Acil bilgi açılıyor")
            } else if cards.isEmpty {
                ContentUnavailableView(
                    "Onaylı rehber bulunamadı",
                    systemImage: "cross.case",
                    description: Text("Acil bir durumda yerel acil yardım hizmetine ulaşın.")
                )
            } else {
                List(cards) { card in
                    NavigationLink(card.topic) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Text(card.text)
                                LabeledContent("Kaynak", value: card.source)
                                LabeledContent("Revizyon", value: card.sourceRevision)
                                LabeledContent("İçerik lisansı", value: card.license)
                                LabeledContent("İnceleme tarihi", value: card.reviewedAt)
                                LabeledContent("Son geçerlilik", value: card.expiresAt)
                                Link("Yayıncı kaynağını aç", destination: card.sourceURL)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                        }
                        .navigationTitle(card.topic)
                    }
                }
            }
        }
        .navigationTitle("Acil Bilgi")
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            loading = true
            if let region = Locale.current.region?.identifier {
                let available = try? await KnowledgeStore.shared.approvedEmergencyCards(region: region)
                guard !Task.isCancelled else { return }
                cards = available ?? []
            } else {
                cards = []
            }
            loading = false
        }
    }
}

struct LibraryView: View {
    private struct SearchScope: Equatable {
        let query: String
        let categoryID: String?
    }

    @State private var categories: [LibraryCategory] = []
    @State private var categoryID: String?
    @State private var query = ""
    @State private var articles: [Article] = []
    @State private var failed = false
    @State private var loading = true

    var body: some View {
        let scope = SearchScope(query: query, categoryID: categoryID)
        Group {
            if loading {
                ProgressView("Kütüphane yükleniyor")
            } else if failed {
                ContentUnavailableView("Kütüphane açılamadı", systemImage: "exclamationmark.circle")
            } else if articles.isEmpty {
                if query.isEmpty {
                    ContentUnavailableView(
                        categoryID == nil ? "Kütüphanede içerik yok" : "Bu kategoride içerik yok",
                        systemImage: "books.vertical"
                    )
                } else {
                    ContentUnavailableView.search(text: query)
                }
            } else {
                List(articles) { article in
                    NavigationLink {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                if article.isSourceDirectory {
                                    Label("Kurum kaynak dizini", systemImage: "building.columns")
                                        .font(.headline)
                                }
                                Text(article.text)
                                LabeledContent("Kaynak", value: article.source)
                                LabeledContent("Revizyon", value: article.revision)
                                LabeledContent("Kategori", value: article.category)
                                LabeledContent("İçerik lisansı", value: article.license)
                                LabeledContent("Yazarlar", value: article.authors)
                                if !article.sourceUpdatedAt.isEmpty {
                                    LabeledContent("Kaynak tarihi", value: article.sourceUpdatedAt)
                                }
                                if let date = article.sourceRetrievedAt {
                                    LabeledContent("Derleme için edinim", value: date)
                                }
                                Text(article.sourceChanges).font(.caption)
                                if let url = article.sourceURL {
                                    Link(article.isSourceDirectory ? "Kurum sayfasını aç (internet gerekir)" : "Kaynak sürümünü aç",
                                         destination: url)
                                }
                                if let url = article.sourceHistoryURL { Link("Katkı ve sürüm geçmişi", destination: url) }
                                if let url = article.licenseURL { Link("Lisans koşullarını aç", destination: url) }
                            }
                            .frame(maxWidth: 640, alignment: .leading)
                            .frame(maxWidth: .infinity)
                            .padding()
                        }
                        .navigationTitle(article.title)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(article.title)
                            Text(article.isSourceDirectory ? "Kurum kaynağı · \(article.source)" : article.source)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Türkçe bilgi ara")
        .navigationTitle("Kütüphane")
        .safeAreaInset(edge: .top, spacing: 0) {
            if !categories.isEmpty {
                LibraryCategoryPicker(categories: categories, selection: $categoryID)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .background(.bar)
            }
        }
        .task {
            if let available = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                categories = available
                if let categoryID, !available.contains(where: { $0.id == categoryID }) {
                    self.categoryID = nil
                }
            }
        }
        .task(id: scope) { await load(scope) }
    }

    private func load(_ scope: SearchScope) async {
        guard !Task.isCancelled else { return }
        loading = true
        do {
            let results = try await KnowledgeStore.shared.search(scope.query, categoryID: scope.categoryID)
            try Task.checkCancellation()
            articles = results
            failed = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
        }
        loading = false
    }
}

private struct LibraryCategoryPicker: View {
    let categories: [LibraryCategory]
    @Binding var selection: String?

    var body: some View {
        Picker("Kategori", selection: $selection) {
            Text("Tüm kategoriler").tag(nil as String?)
            ForEach(categories.filter { $0.parentID == nil }) { root in
                Section(root.name) {
                    Text("\(root.name) · Tümü (\(root.articleCount))").tag(Optional(root.id))
                    ForEach(categories.filter { $0.parentID == root.id }) { child in
                        Text("\(child.name) (\(child.articleCount))").tag(Optional(child.id))
                    }
                }
            }
        }
        .pickerStyle(.menu)
    }
}

struct AssistantView: View {
    let useAI: Bool

    @State private var query = ""
    @State private var categories: [LibraryCategory] = []
    @State private var categoryID: String?
    @State private var answer: Answer?
    @State private var request: Task<Void, Never>?

    var body: some View {
        List {
            Section("Yerel kaynak araması") {
                LabeledContent("Yerel AI", value: useAI ? "Açık" : "Kapalı")
                if !categories.isEmpty {
                    LibraryCategoryPicker(categories: categories, selection: $categoryID)
                }
                TextField("Bir konu yazın", text: $query)
                    .submitLabel(.search)
                    .onSubmit(search)
                if let request {
                    Button("İptal", role: .cancel) {
                        request.cancel()
                        self.request = nil
                    }
                    ProgressView("Yerel kaynaklar aranıyor")
                } else {
                    Button(useAI ? "Yanıt oluştur" : "Kaynakları bul", action: search)
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if let answer {
                Section("Sonuç") {
                    Text(answer.message)
                    if answer.kind == .groundedSummary {
                        ForEach(answer.claims) { claim in
                            sourceRow(text: claim.text, source: claim.source, excerpt: claim.excerpt)
                        }
                    } else {
                        ForEach(answer.sources) { source in
                            sourceRow(text: source.text, source: source)
                        }
                    }
                }
            }
        }
        .navigationTitle("Asistan")
        .task {
            if let available = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                categories = available
                if let categoryID, !available.contains(where: { $0.id == categoryID }) {
                    self.categoryID = nil
                }
            }
        }
        .onChange(of: categoryID) {
            cancelSearch()
            answer = nil
        }
        .onDisappear(perform: cancelSearch)
        .onChange(of: useAI) {
            cancelSearch()
            answer = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            cancelSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            cancelSearch()
        }
    }

    private func sourceRow(text: String, source: Article, excerpt: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(source.title).font(.headline)
            Text(text)
            if let excerpt {
                DisclosureGroup("Dayanak pasaj") {
                    Text(excerpt).font(.subheadline)
                }
            }
            if let passage = source.passage {
                Text("\(passage.section) · Pasaj \(passage.ordinal)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(source.source) · \(source.revision)")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let url = source.sourceURL {
                Link("Kaynak sürümünü aç", destination: url)
                    .font(.caption)
            }
        }
    }

    private func cancelSearch() {
        request?.cancel()
        request = nil
    }

    private func search() {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard request == nil, !term.isEmpty else { return }
        answer = nil
        let scope = categoryID
        request = Task { @MainActor in
            defer {
                if !Task.isCancelled { request = nil }
            }
            do {
                let result = try await RAGEngine.answer(term, useAI: useAI, categoryID: scope)
                try Task.checkCancellation()
                answer = result
            } catch {
                // Cancelled requests leave the screen ready for the next query.
            }
        }
    }
}

struct SettingsView: View {
    @Binding var useAI: Bool
    @State private var installedBytes: Int64?
    @State private var articleCount: Int?
    @State private var expectedHash = ModelStorage.recommendedSHA256
    @State private var importing = false
    @State private var operation: Task<Void, Never>?
    @State private var message: String?

    var body: some View {
        Form {
            Section("Kütüphane") {
                LabeledContent("İçerik dili", value: "Türkçe")
                if let articleCount {
                    LabeledContent("İçerik", value: "\(articleCount) Türkçe kütüphane kaydı")
                }
            }
            Section("Yerel model") {
                Toggle("Yerel AI", isOn: $useAI)
                if let installedBytes {
                    LabeledContent("Kurulu dosya", value: ByteCountFormatter.string(
                        fromByteCount: installedBytes, countStyle: .file
                    ))
                }
                Text("Qwen3 0.6B GGUF, uygun yerel kaynaklardan Türkçe yanıt oluşturur.")
                    .foregroundStyle(.secondary)
                TextField("Kaynağın SHA-256 değeri", text: $expectedHash)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(operation != nil)
                Button("GGUF dosyasını seç") { importing = true }
                    .disabled(operation != nil || expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).count != 64)
                if let operation {
                    ProgressView("Model dosyası işleniyor")
                    Button("İptal", role: .cancel) { operation.cancel() }
                }
                if installedBytes != nil {
                    Button("Model dosyasını kaldır", role: .destructive, action: remove)
                        .disabled(operation != nil)
                }
                if let message { Text(message) }
            }
        }
        .navigationTitle("Ayarlar")
        .task {
            if let categories = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                articleCount = categories.filter { $0.parentID == nil }.reduce(0) { $0 + $1.articleCount }
            }
            do {
                installedBytes = try await ModelStorage.shared.installedBytes()
            } catch {
                message = error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [UTType(filenameExtension: "gguf") ?? .data]
        ) { result in
            switch result {
            case .success(let url): install(url)
            case .failure(let error): message = error.localizedDescription
            }
        }
    }

    private func install(_ url: URL) {
        let hash = expectedHash
        message = nil
        operation = Task { @MainActor in
            defer { operation = nil }
            do {
                let result = try await ModelStorage.shared.install(url, expectedHash: hash)
                installedBytes = result.bytes
                expectedHash = ModelStorage.recommendedSHA256
                message = "Model dosyası kaydedildi."
            } catch is CancellationError {
                message = "Aktarım iptal edildi."
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func remove() {
        operation = Task { @MainActor in
            defer { operation = nil }
            do {
                try await ModelStorage.shared.remove()
                installedBytes = nil
                message = "Model dosyası kaldırıldı."
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
