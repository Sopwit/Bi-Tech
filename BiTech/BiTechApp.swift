import SwiftUI
import UniformTypeIdentifiers
import UIKit

@main
struct BiTechApp: App {
    @State private var selectedTab = 0
    @State private var selectedCategoryID: String?
    @AppStorage("localAIEnabled") private var localAIEnabled = true

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeView(selectedTab: $selectedTab, selectedCategoryID: $selectedCategoryID)
                }
                .tabItem { Label("Ana Sayfa", systemImage: "house") }
                .tag(0)
                NavigationStack {
                    LibraryView(categoryID: $selectedCategoryID)
                }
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
    @Binding var selectedCategoryID: String?
    @Environment(\.scenePhase) private var scenePhase
    @State private var offlineStatus = OfflineStatus.checking
    @State private var rootCategories: [LibraryCategory] = []
    @State private var modelBytes: Int64?

    private var totalArticles: Int {
        rootCategories.reduce(0) { $0 + $1.articleCount }
    }

    var body: some View {
        List {
            Section {
                Button {
                    selectedTab = 3
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "cross.case.fill")
                            .font(.title3)
                            .foregroundStyle(.red)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Acil Bilgi")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Model gerektirmeden çevrim dışı erişim")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 6)
                }
            }

            Section("Durum") {
                switch offlineStatus {
                case .checking:
                    HStack {
                        Text("Kütüphane")
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                case .ready:
                    LabeledContent("Kütüphane", value: "\(totalArticles) kayıt")
                case .empty:
                    LabeledContent("Kütüphane", value: "Boş")
                case .unavailable:
                    LabeledContent("Kütüphane", value: "Erişilemiyor")
                }

                LabeledContent(
                    "Yerel model",
                    value: modelBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Kurulu değil"
                )
            }

            Section("Bölümler") {
                Button {
                    selectedTab = 1
                } label: {
                    HStack {
                        Label("Kütüphane", systemImage: "books.vertical")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                Button {
                    selectedTab = 2
                } label: {
                    HStack {
                        Label("Asistan", systemImage: "bubble.left")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            if !rootCategories.isEmpty {
                Section("Kategoriler") {
                    ForEach(rootCategories) { category in
                        Button {
                            selectedCategoryID = category.id
                            selectedTab = 1
                        } label: {
                            HStack {
                                Text(category.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(category.articleCount)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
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
                rootCategories = categories.filter { $0.parentID == nil }
                offlineStatus = rootCategories.contains { $0.articleCount > 0 } ? .ready : .empty
            } catch {
                guard !Task.isCancelled else { return }
                offlineStatus = .unavailable
            }
            if let bytes = try? await ModelStorage.shared.installedBytes(), !Task.isCancelled {
                modelBytes = bytes
            }
        }
    }
}

private struct EmergencyView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var cards: [EmergencyCard] = []
    @State private var directories: [Article] = []
    @State private var loading = true

    var body: some View {
        List {
            Section {
                if let emergencyURL = URL(string: "tel:112") {
                    Link(destination: emergencyURL) {
                        HStack(spacing: 12) {
                            Image(systemName: "phone.fill")
                                .font(.title3)
                                .foregroundStyle(.red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("112 Acil Çağrı Merkezi")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("Hayati tehlike varsa doğrudan arayın")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if loading {
                Section {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Kontrol ediliyor...")
                            .foregroundStyle(.secondary)
                    }
                }
            } else if !cards.isEmpty {
                Section("Onaylı rehberler") {
                    ForEach(cards) { card in
                        NavigationLink {
                            EmergencyCardDetail(card: card)
                                .navigationTitle(card.topic)
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Text(card.topic)
                        }
                    }
                }
            } else {
                Section("Onaylı rehberler") {
                    Text("Bölgenizde henüz uzman onaylı acil bilgi kartı bulunmuyor.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if !directories.isEmpty {
                Section("Resmî kaynak dizini") {
                    ForEach(directories) { item in
                        NavigationLink {
                            ArticleDetailView(article: item)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.body)
                                Text(item.source)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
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
            if let all = try? await KnowledgeStore.shared.search(""), !Task.isCancelled {
                directories = all.filter(\.isSourceDirectory)
            }
            loading = false
        }
    }
}

private struct EmergencyCardDetail: View {
    let card: EmergencyCard

    var body: some View {
        List {
            Section {
                Text(card.text)
                    .font(.body)
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }
            Section("Kaynak bilgileri") {
                LabeledContent("Kaynak", value: card.source)
                LabeledContent("Revizyon", value: card.sourceRevision)
                LabeledContent("Lisans", value: card.license)
                LabeledContent("İnceleme", value: card.reviewedAt)
                LabeledContent("Geçerlilik", value: card.expiresAt)
                Link("Yayıncı kaynağını aç", destination: card.sourceURL)
            }
        }
    }
}

struct LibraryView: View {
    private struct SearchScope: Equatable {
        let query: String
        let categoryID: String?
    }

    @Binding var categoryID: String?
    @State private var categories: [LibraryCategory] = []
    @State private var query = ""
    @State private var articles: [Article] = []
    @State private var failed = false
    @State private var loading = true

    private var selectedCategoryName: String? {
        guard let categoryID else { return nil }
        return categories.first(where: { $0.id == categoryID })?.name
    }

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
                List {
                    if let name = selectedCategoryName {
                        Section {
                            HStack {
                                Text(name)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Button("Tümünü göster") {
                                    categoryID = nil
                                }
                                .font(.caption)
                            }
                        }
                    }

                    Section {
                        ForEach(articles) { article in
                            NavigationLink {
                                ArticleDetailView(article: article)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    if article.isSourceDirectory {
                                        Image(systemName: "building.columns")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .padding(.top, 3)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(article.title)
                                            .font(.body)
                                        Text(article.isSourceDirectory
                                             ? "Kurum kaynağı · \(article.source)"
                                             : "\(article.category) · \(article.source)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Türkçe bilgi ara")
        .navigationTitle("Kütüphane")
        .toolbar {
            if !categories.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Tüm kategoriler") { categoryID = nil }
                        ForEach(categories.filter { $0.parentID == nil }) { root in
                            Section(root.name) {
                                Button("\(root.name) · Tümü (\(root.articleCount))") {
                                    categoryID = root.id
                                }
                                ForEach(categories.filter { $0.parentID == root.id }) { child in
                                    Button("\(child.name) (\(child.articleCount))") {
                                        categoryID = child.id
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: categoryID == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Kategori filtresi")
                }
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

private struct ArticleDetailView: View {
    let article: Article

    var body: some View {
        List {
            Section {
                if article.isSourceDirectory {
                    Label("Kurum kaynak dizini", systemImage: "building.columns")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Text(article.text)
                    .font(.body)
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }

            Section("Kaynak bilgileri") {
                LabeledContent("Kaynak", value: article.source)
                LabeledContent("Kategori", value: article.category)
                LabeledContent("Revizyon", value: article.revision)
                LabeledContent("Lisans", value: article.license)
                LabeledContent("Yazarlar", value: article.authors)
                if !article.sourceUpdatedAt.isEmpty {
                    LabeledContent("Kaynak tarihi", value: article.sourceUpdatedAt)
                }
                if let date = article.sourceRetrievedAt {
                    LabeledContent("Edinim tarihi", value: date)
                }
                Text(article.sourceChanges)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if article.sourceURL != nil || article.sourceHistoryURL != nil || article.licenseURL != nil {
                Section("Bağlantılar") {
                    if let url = article.sourceURL {
                        Link(
                            article.isSourceDirectory ? "Kurum sayfasını aç (internet gerekir)" : "Kaynak sürümünü aç",
                            destination: url
                        )
                    }
                    if let url = article.sourceHistoryURL {
                        Link("Katkı ve sürüm geçmişi", destination: url)
                    }
                    if let url = article.licenseURL {
                        Link("Lisans koşulları", destination: url)
                    }
                }
            }
        }
        .navigationTitle(article.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ChatMessage: Identifiable {
    enum Role {
        case user, assistant
    }

    let id = UUID()
    let role: Role
    let text: String
    let answer: Answer?
    let timestamp = Date()

    init(role: Role, text: String, answer: Answer? = nil) {
        self.role = role
        self.text = text
        self.answer = answer
    }
}

struct AssistantView: View {
    let useAI: Bool

    @State private var query = ""
    @State private var categories: [LibraryCategory] = []
    @State private var categoryID: String?
    @State private var messages: [ChatMessage] = []
    @State private var request: Task<Void, Never>?
    @FocusState private var composerFocused: Bool

    private var selectedCategoryName: String? {
        guard let categoryID else { return nil }
        return categories.first(where: { $0.id == categoryID })?.name
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if messages.isEmpty && request == nil {
                        emptyState
                    } else {
                        ForEach(messages) { message in
                            messageBubble(message)
                                .id(message.id)
                        }
                        if request != nil {
                            typingBubble
                                .id("typing-indicator")
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) {
                scrollToBottom(proxy)
            }
            .onChange(of: request != nil) {
                scrollToBottom(proxy)
            }
        }
        .background(Color(.systemBackground))
        .navigationTitle("Asistan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !categories.isEmpty {
                    Menu {
                        Button("Tüm kategoriler") { categoryID = nil }
                        ForEach(categories.filter { $0.parentID == nil }) { root in
                            Section(root.name) {
                                Button("\(root.name) · Tümü (\(root.articleCount))") {
                                    categoryID = root.id
                                }
                                ForEach(categories.filter { $0.parentID == root.id }) { child in
                                    Button("\(child.name) (\(child.articleCount))") {
                                        categoryID = child.id
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: categoryID == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Kategori filtresi")
                }
                Button {
                    cancelSearch()
                    messages.removeAll()
                    query = ""
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .disabled(messages.isEmpty && request == nil)
                .accessibilityLabel("Yeni sohbet")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            composerBar
        }
        .task {
            if let available = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                categories = available
                if let categoryID, !available.contains(where: { $0.id == categoryID }) {
                    self.categoryID = nil
                }
            }
        }
        .onDisappear(perform: cancelSearch)
        .onChange(of: useAI) {
            cancelSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            cancelSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            cancelSearch()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 140)
            Text(useAI ? "Yerel asistan hazır" : "Yerel AI kapalı")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(useAI
                 ? "Yanıtlar yerel kütüphaneden doğrulanır."
                 : "Sorular doğrudan yerel kaynaklardan aranır.")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func messageBubble(_ message: ChatMessage) -> some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 56)
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .textSelection(.enabled)
            }
        } else {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    if let answer = message.answer {
                        assistantContent(answer)
                    } else {
                        Text(message.text)
                            .font(.body)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Spacer(minLength: 40)
            }
        }
    }

    @ViewBuilder
    private func assistantContent(_ answer: Answer) -> some View {
        switch answer.kind {
        case .groundedSummary:
            ForEach(answer.claims) { claim in
                Text(claim.text)
                    .font(.body)
                    .textSelection(.enabled)
            }
            if !answer.claims.isEmpty {
                DisclosureGroup("Kaynaklar (\(answer.claims.count))") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(answer.claims) { claim in
                            sourceMeta(source: claim.source, excerpt: claim.excerpt)
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        case .generalAI:
            if let generated = answer.generatedText {
                Text(generated)
                    .font(.body)
                    .textSelection(.enabled)
            }
            Text("Yerel model · Kaynak dışı")
                .font(.caption2)
                .foregroundStyle(.secondary)
            if !answer.sources.isEmpty {
                DisclosureGroup("İlgili kaynaklar (\(answer.sources.count))") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(answer.sources) { source in
                            sourceMeta(source: source, excerpt: source.text)
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        case .emergencyCard:
            if let card = answer.emergencyCard {
                Text(card.topic).font(.headline)
                EmergencyCardDetail(card: card)
            }
        case .sourceExcerpt:
            if let first = answer.sources.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text(first.title).font(.subheadline.weight(.semibold))
                    Text(first.text)
                        .font(.body)
                        .textSelection(.enabled)
                }
            }
            if !answer.sources.isEmpty {
                DisclosureGroup("Kaynaklar (\(answer.sources.count))") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(answer.sources) { source in
                            sourceMeta(source: source, excerpt: source.articleID == answer.sources.first?.articleID ? nil : source.text)
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        case .restricted, .insufficientEvidence, .unavailable:
            Text(answer.message)
                .font(.body)
                .foregroundStyle(answer.kind == .restricted ? .red : .primary)
        }
    }

    private func sourceMeta(source: Article, excerpt: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(source.title).font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
            if let excerpt {
                Text(excerpt)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
            }
            if let passage = source.passage {
                Text("\(passage.section) · Pasaj \(passage.ordinal)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text("\(source.source) · \(source.revision)")
                .font(.caption2)
                .foregroundStyle(.secondary)
            if let url = source.sourceURL {
                Link("Kaynak", destination: url)
                    .font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private var typingBubble: some View {
        HStack {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(useAI ? "Yanıt hazırlanıyor" : "Aranıyor")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Spacer()
        }
    }

    private var composerBar: some View {
        VStack(spacing: 6) {
            if let name = selectedCategoryName {
                HStack {
                    Button {
                        categoryID = nil
                    } label: {
                        Label(name, systemImage: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 16)
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("Soru yaz", text: $query, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($composerFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .submitLabel(.send)
                    .onSubmit {
                        send(query)
                    }

                if request != nil {
                    Button {
                        cancelSearch()
                    } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.red)
                    }
                    .accessibilityLabel("Durdur")
                } else {
                    Button {
                        send(query)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(canSend ? Color.accentColor : Color.secondary.opacity(0.35))
                    }
                    .disabled(!canSend)
                    .accessibilityLabel("Gönder")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private var canSend: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        if request != nil {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("typing-indicator", anchor: .bottom)
            }
        } else if let last = messages.last {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private func cancelSearch() {
        request?.cancel()
        request = nil
    }

    private func send(_ raw: String) {
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard request == nil, !term.isEmpty else { return }
        query = ""
        composerFocused = false
        messages.append(ChatMessage(role: .user, text: term))
        let scope = categoryID
        request = Task { @MainActor in
            defer {
                if !Task.isCancelled { request = nil }
            }
            do {
                let result = try await RAGEngine.answer(term, useAI: useAI, categoryID: scope)
                try Task.checkCancellation()
                messages.append(ChatMessage(role: .assistant, text: result.message, answer: result))
            } catch {
                // Cancelled requests leave the chat ready for the next message.
            }
        }
    }
}

struct SettingsView: View {
    @Binding var useAI: Bool
    @State private var installedBytes: Int64?
    @State private var articleCount: Int?
    @State private var categoryCount: Int?
    @State private var expectedHash = ModelStorage.recommendedSHA256
    @State private var importing = false
    @State private var confirmRemove = false
    @State private var operation: Task<Void, Never>?
    @State private var message: String?

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.0.1"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        Form {
            Section("Kütüphane") {
                LabeledContent("Dil", value: "Türkçe")
                if let articleCount {
                    LabeledContent("Toplam kayıt", value: "\(articleCount)")
                }
                if let categoryCount {
                    LabeledContent("Ana kategori", value: "\(categoryCount)")
                }
            }

            Section("Yerel model") {
                Toggle("Yerel AI", isOn: $useAI)
                LabeledContent("Durum", value: installedBytes == nil ? "Kurulu değil" : "Kurulu")
                if let installedBytes {
                    LabeledContent("Dosya boyutu", value: ByteCountFormatter.string(
                        fromByteCount: installedBytes, countStyle: .file
                    ))
                }
                Button("GGUF dosyası seç") { importing = true }
                    .disabled(operation != nil || expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).count != 64)

                if let operation {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("İşleniyor...")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("İptal", role: .cancel) { operation.cancel() }
                    }
                }

                if installedBytes != nil {
                    Button("Model dosyasını kaldır", role: .destructive) {
                        confirmRemove = true
                    }
                    .disabled(operation != nil)
                }

                DisclosureGroup("Gelişmiş · SHA-256") {
                    TextField("64 karakterli SHA-256", text: $expectedHash)
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(operation != nil)
                    Button("Varsayılanı kullan") {
                        expectedHash = ModelStorage.recommendedSHA256
                    }
                    .font(.caption)
                    .disabled(operation != nil)
                }
                .font(.subheadline)

                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Hakkında") {
                LabeledContent("Uygulama", value: "Bi-Tech")
                LabeledContent("Sürüm", value: appVersion)
                LabeledContent("Çalışma modu", value: "Çevrim dışı")
            }
        }
        .navigationTitle("Ayarlar")
        .confirmationDialog(
            "Model dosyasını kaldırmak istiyor musunuz?",
            isPresented: $confirmRemove,
            titleVisibility: .visible
        ) {
            Button("Kaldır", role: .destructive, action: remove)
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Yerel kütüphane ve acil bilgi ekranı çalışmaya devam eder.")
        }
        .task {
            if let categories = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                let roots = categories.filter { $0.parentID == nil }
                categoryCount = roots.count
                articleCount = roots.reduce(0) { $0 + $1.articleCount }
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
