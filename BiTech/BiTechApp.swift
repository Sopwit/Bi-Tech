import SwiftUI
import UniformTypeIdentifiers
import UIKit

private enum MainTab: Hashable {
    case home, assistant, emergency
}

@main
struct BiTechApp: App {
    @StateObject private var assistantSession = AssistantSession()
    @AppStorage("localAIEnabled") private var localAIEnabled = true
    @AppStorage("strictGroundedOnly") private var strictGroundedOnly = true
    @AppStorage("strictGroundedOnlyUserSet") private var strictGroundedOnlyUserSet = false
    @State private var selectedTab: MainTab = .home

    init() {
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "strictGroundedOnlyUserSet") {
            defaults.set(true, forKey: "strictGroundedOnly")
        }
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeView(useAI: $localAIEnabled, selectedTab: $selectedTab)
                }
                .tabItem { Label("Ana Sayfa", systemImage: "house.fill") }
                .tag(MainTab.home)

                NavigationStack {
                    AssistantView(
                        useAI: $localAIEnabled,
                        strictGroundedOnly: strictGroundedOnly,
                        session: assistantSession
                    )
                }
                .tabItem { Label("Asistan", systemImage: "bubble.left.fill") }
                .tag(MainTab.assistant)

                NavigationStack { EmergencyView() }
                    .tabItem { Label("Acil Bilgi", systemImage: "cross.case.fill") }
                .tag(MainTab.emergency)
            }
            .tint(FieldStyle.accent)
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
    @Binding var useAI: Bool
    @Binding var selectedTab: MainTab
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var rootCategories: [LibraryCategory] = []
    @State private var loading = true
    @State private var failed = false

    private var featuredCategories: [LibraryCategory] {
        let order = ["preparedness", "survival", "communication", "disasters", "first-aid", "safety", "hygiene", "technical"]
        let known = order.compactMap { id in rootCategories.first { $0.id == id } }
        let remaining = rootCategories.filter { $0.id != Article.readingCategoryID && !order.contains($0.id) }
        return known + remaining
    }

    private var libraryStatus: String {
        if loading { return "Kütüphane kontrol ediliyor" }
        if failed { return "Kütüphaneye erişilemiyor" }
        return rootCategories.isEmpty ? "Kütüphane boş" : "Çevrimdışı kütüphane"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                FieldHero(
                    title: "İnternetsiz bilgiye ulaş",
                    detail: "Afet hazırlığı ve sahada işine yarayacak bilgiler cihazında.",
                    status: libraryStatus,
                    symbol: failed ? "exclamationmark.circle" : "internaldrive"
                ) {
                    NavigationLink {
                        LibraryView(startWithSearch: true)
                    } label: {
                        Label("Kütüphanede ara", systemImage: "magnifyingglass")
                            .font(.headline)
                            .foregroundStyle(FieldStyle.forest)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.horizontal, 15)
                            .background(FieldStyle.mint, in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                quickActions

                NavigationLink {
                    ReadingShelfView()
                } label: {
                    FieldRow(
                        title: "Hikâyeler ve okuma",
                        detail: rootCategories.first { $0.id == Article.readingCategoryID }.map { "\($0.articleCount) çevrimdışı okuma" },
                        symbol: "book.closed.fill",
                        tint: FieldStyle.ochre
                    )
                    .fieldPanel()
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 12) {
                    FieldHeading(title: "Konular")
                    if failed {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Konular açılamadı", systemImage: "exclamationmark.circle")
                            Button("Yeniden dene") { Task { await loadCategories() } }
                                .buttonStyle(.bordered)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fieldPanel()
                    } else if loading, featuredCategories.isEmpty {
                        ProgressView("Konular yükleniyor")
                            .frame(maxWidth: .infinity, minHeight: 92)
                    } else if featuredCategories.isEmpty {
                        Text("Bu pakette gösterilecek konu yok.")
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: [
                            GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 280 : 151), spacing: 12)
                        ], alignment: .leading, spacing: 12) {
                            ForEach(featuredCategories) { category in
                                NavigationLink {
                                    LibraryView(initialCategoryID: category.id)
                                } label: {
                                    categoryCard(category)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .fieldPage()
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(FieldStyle.canvas)
        .navigationTitle("Bi-Tech")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView(useAI: $useAI)
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Ayarlar")
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await loadCategories()
        }
    }

    private var quickActions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            quickAction("Asistana sor", symbol: "bubble.left.fill", tint: FieldStyle.accent, target: .assistant)
            quickAction("Acil Bilgi", symbol: "cross.case.fill", tint: FieldStyle.emergency, target: .emergency)
        }
    }

    private func quickAction(_ title: String, symbol: String, tint: Color, target: MainTab) -> some View {
        Button {
            selectedTab = target
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 48)
            .padding(.horizontal, 12)
            .fieldPanel(radius: 13)
            .contentShape(.rect(cornerRadius: 13))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func categoryCard(_ category: LibraryCategory) -> some View {
        let symbol = FieldStyle.categoryIcon(category.id)
        let tint = FieldStyle.categoryTint(category.id)
        if dynamicTypeSize.isAccessibilitySize {
            FieldRow(
                title: category.name, detail: "\(category.articleCount) kayıt", symbol: symbol, tint: tint
            )
            .fieldPanel()
        } else {
            VStack(alignment: .leading, spacing: 9) {
                FieldGlyph(name: symbol, tint: tint)
                Text(category.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(category.articleCount) kayıt")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: 99, alignment: .topLeading)
            .padding(14)
            .fieldPanel()
            .contentShape(.rect(cornerRadius: 18))
        }
    }

    private func loadCategories() async {
        loading = true
        do {
            let categories = try await KnowledgeStore.shared.categories()
            try Task.checkCancellation()
            rootCategories = categories.filter { $0.parentID == nil }
            failed = false
        } catch is CancellationError {
            return
        } catch {
            failed = true
        }
        loading = false
    }
}

private func directoryTopic(_ title: String) -> String {
    let parts = title.components(separatedBy: " — ")
    return parts.count > 1 ? parts.dropFirst().joined(separator: " — ") : title
}

private struct EmergencyView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var cards: [EmergencyCard] = []
    @State private var directories: [Article] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                emergencyAction

                VStack(alignment: .leading, spacing: 12) {
                    FieldHeading(title: "Onaylı acil rehberler")
                    if loading {
                        ProgressView("Rehberler kontrol ediliyor")
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fieldPanel()
                    } else if failed {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Rehberler yüklenemedi", systemImage: "exclamationmark.circle")
                            Button("Yeniden dene") { Task { await load() } }
                                .buttonStyle(.bordered)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fieldPanel()
                    } else if cards.isEmpty {
                        FieldRow(
                            title: "Bölgen için onaylı kart yok",
                            detail: "Hazırlık bilgileri için aşağıdaki kurum kaynaklarına bakabilirsin.",
                            symbol: "checkmark.shield",
                            tint: FieldStyle.ochre,
                            trailing: nil
                        )
                        .fieldPanel()
                    } else {
                        ForEach(cards) { card in
                            NavigationLink {
                                EmergencyCardDetail(card: card)
                                    .navigationTitle("Acil rehber")
                                    .navigationBarTitleDisplayMode(.inline)
                            } label: {
                                FieldRow(title: card.topic, detail: card.source, symbol: "cross.case", tint: FieldStyle.emergency)
                                    .fieldPanel()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !directories.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        FieldHeading(
                            title: "Resmî kaynaklar",
                            detail: "Kurum bilgileri cihazda saklanır. Web sayfaları internetle açılır."
                        )
                        ForEach(directories) { item in
                            NavigationLink {
                                ArticleDetailView(article: item)
                            } label: {
                                FieldRow(title: directoryTopic(item.title), detail: item.source, symbol: "building.columns")
                                    .fieldPanel(radius: 15)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .fieldPage(maxWidth: 680)
        }
        .background(FieldStyle.canvas)
        .navigationTitle("Acil Bilgi")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await load()
        }
    }

    private var emergencyAction: some View {
        let number = Self.regionalEmergencyNumber(for: Locale.current.region?.identifier)
        return VStack(alignment: .leading, spacing: 12) {
            Label("Acil çağrı", systemImage: "cross.case.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(red: 1, green: 0.80, blue: 0.76))
            Text(number ?? "Yerel acil yardım")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(number == nil
                 ? "Hayati tehlikede bulunduğun bölgenin acil yardım hizmetine ulaş."
                 : "Hayati tehlikede bulunduğun bölgenin acil çağrı hattını ara.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if let number, let url = URL(string: "tel:\(number)") {
                Link(destination: url) {
                    Label("\(number) numarasını ara", systemImage: "phone.fill")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.36, green: 0.085, blue: 0.065))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .padding(.horizontal, 12)
                        .background(Color(red: 1, green: 0.90, blue: 0.87), in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(Color(red: 0.43, green: 0.115, blue: 0.094), in: .rect(cornerRadius: 26))
    }

    private func load() async {
        loading = true
        do {
            let entries = try await KnowledgeStore.shared.search("")
            try Task.checkCancellation()
            directories = entries.filter(\.isSourceDirectory)
            if let region = Locale.current.region?.identifier {
                cards = try await KnowledgeStore.shared.approvedEmergencyCards(region: region)
            } else {
                cards = []
            }
            try Task.checkCancellation()
            failed = false
        } catch is CancellationError {
            return
        } catch {
            failed = true
        }
        loading = false
    }

    private static func regionalEmergencyNumber(for regionCode: String?) -> String? {
        guard let code = regionCode?.uppercased() else { return nil }
        let number112: Set<String> = [
            "TR", "DE", "FR", "IT", "ES", "NL", "BE", "AT", "CH", "PL", "PT", "GR",
            "SE", "NO", "FI", "DK", "IE", "CZ", "HU", "RO", "BG", "HR", "SK", "SI",
            "EE", "LV", "LT", "CY", "MT", "LU", "IS", "IN"
        ]
        if number112.contains(code) { return "112" }
        switch code {
        case "US", "CA", "MX": return "911"
        case "GB": return "999"
        case "AU": return "000"
        case "NZ": return "111"
        case "JP": return "119"
        case "KR": return "119"
        default: return nil
        }
    }
}

private struct EmergencyCardDetail: View {
    let card: EmergencyCard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("Uzman onaylı acil rehber", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FieldStyle.accent)
                Text(card.topic)
                    .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                Text(card.text)
                    .font(.body)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(17)
                    .fieldPanel()

                VStack(alignment: .leading, spacing: 10) {
                    FieldHeading(title: "Kaynak bilgileri")
                    LabeledContent("Kaynak", value: card.source)
                    LabeledContent("Revizyon", value: card.sourceRevision)
                    LabeledContent("Lisans", value: card.license)
                    LabeledContent("İnceleme", value: card.reviewedAt)
                    LabeledContent("Geçerlilik", value: card.expiresAt)
                }
                .font(.subheadline)
                .padding(16)
                .fieldPanel()

                Link(destination: card.sourceURL) {
                    FieldRow(
                        title: "Yayıncı kaynağını aç",
                        detail: "İnternet bağlantısı gerekir",
                        symbol: "globe", trailing: "arrow.up.right"
                    )
                    .fieldPanel(radius: 14)
                }
                .buttonStyle(.plain)
            }
            .fieldPage(maxWidth: 680)
        }
        .background(FieldStyle.canvas)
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
    @State private var searchPresented = false
    @State private var articles: [Article] = []
    @State private var failed = false
    @State private var loading = true

    init(initialCategoryID: String? = nil, startWithSearch: Bool = false) {
        _categoryID = State(initialValue: initialCategoryID)
        _searchPresented = State(initialValue: startWithSearch)
    }

    private var selectedCategoryName: String? {
        guard let categoryID else { return nil }
        return categories.first(where: { $0.id == categoryID })?.name
    }

    var body: some View {
        let scope = SearchScope(query: query, categoryID: categoryID)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    FieldHeading(
                        title: selectedCategoryName ?? (query.isEmpty ? "Tüm kayıtlar" : "Arama sonuçları"),
                        detail: loading || failed || articles.isEmpty ? nil : "\(articles.count) kayıt gösteriliyor"
                    )
                    if selectedCategoryName != nil {
                        Button {
                            categoryID = nil
                        } label: {
                            Label("Filtreyi kaldır", systemImage: "xmark")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 11)
                                .frame(minHeight: 44)
                                .background(FieldStyle.inset, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 4)

                if loading {
                    ProgressView("Kayıtlar yükleniyor")
                        .frame(maxWidth: .infinity, minHeight: 144)
                } else if failed {
                    ContentUnavailableView {
                        Label("Kütüphane açılamadı", systemImage: "exclamationmark.circle")
                    } actions: {
                        Button("Yeniden dene") { Task { await load(scope) } }
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .fieldPanel()
                } else if articles.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("Bu görünümde kayıt yok", systemImage: "books.vertical")
                            .frame(maxWidth: .infinity, minHeight: 180)
                            .fieldPanel()
                    } else {
                        ContentUnavailableView.search(text: query)
                            .frame(maxWidth: .infinity, minHeight: 180)
                            .fieldPanel()
                    }
                } else {
                    ForEach(articles) { article in
                        NavigationLink {
                            if article.isReadingEntry {
                                StoryReaderView(article: article)
                            } else {
                                ArticleDetailView(article: article)
                            }
                        } label: {
                            resultRow(article)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .fieldPage()
        }
        .background(FieldStyle.canvas)
        .scrollDismissesKeyboard(.interactively)
        .searchable(
            text: $query, isPresented: $searchPresented,
            placement: .navigationBarDrawer(displayMode: .always), prompt: "Başlık veya konu ara"
        )
        .navigationTitle("Kütüphane")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !categories.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    CategoryFilterMenu(categories: categories, categoryID: $categoryID)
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

    private func resultRow(_ article: Article) -> some View {
        HStack(spacing: 13) {
            if LibraryImageStore.entry(for: article.title) != nil {
                LibraryAsyncImage(title: article.title, width: 54, height: 54, cornerRadius: 11)
                    .accessibilityHidden(true)
            } else {
                FieldGlyph(
                    name: article.isSourceDirectory ? "building.columns" : FieldStyle.categoryIcon(article.categoryID),
                    tint: FieldStyle.categoryTint(article.categoryID)
                )
                .frame(width: 54)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(article.isSourceDirectory ? directoryTopic(article.title) : article.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(article.isSourceDirectory ? article.source : article.category)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(13)
        .fieldPanel(radius: 15)
        .contentShape(.rect(cornerRadius: 15))
    }

    private func load(_ scope: SearchScope) async {
        guard !Task.isCancelled else { return }
        loading = true
        do {
            let results: [Article]
            if scope.categoryID == Article.readingCategoryID {
                let entries = try await KnowledgeStore.shared.search("", categoryID: scope.categoryID)
                results = entries.matchingReadingTitles(scope.query)
            } else {
                results = try await KnowledgeStore.shared.search(scope.query, categoryID: scope.categoryID)
            }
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

private struct CategoryFilterMenu: View {
    let categories: [LibraryCategory]
    @Binding var categoryID: String?

    var body: some View {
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

private enum LibraryImageStore {
    struct Entry: Decodable, Sendable {
        let file: String
        let source: String
        let license: String
        let author: String?
        let file_page_url: String?
        let license_url: String?
    }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()

    private static let entries: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "LibraryImages"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else {
            return [:]
        }
        return decoded
    }()

    static func entry(for title: String) -> Entry? {
        entries[title]
    }

    static var totalEntries: Int {
        entries.count
    }

    static var uniqueFiles: Int {
        Set(entries.values.map(\.file)).count
    }

    static func cachedImage(for title: String) -> UIImage? {
        cache.object(forKey: title as NSString)
    }

    static func loadImage(for title: String) async -> UIImage? {
        let key = title as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let entry = entries[title],
              let url = Bundle.main.url(forResource: entry.file, withExtension: nil, subdirectory: "LibraryImages") else {
            return nil
        }
        let decoded: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return UIImage(data: data)
        }.value
        if let decoded {
            cache.setObject(decoded, forKey: key)
        }
        return decoded
    }
}

private struct LibraryAsyncImage: View {
    let title: String
    var width: CGFloat? = nil
    let height: CGFloat
    let cornerRadius: CGFloat
    @State private var image: UIImage?

    init(title: String, width: CGFloat? = nil, height: CGFloat, cornerRadius: CGFloat) {
        self.title = title
        self.width = width
        self.height = height
        self.cornerRadius = cornerRadius
        _image = State(initialValue: LibraryImageStore.cachedImage(for: title))
    }

    var body: some View {
        Color(.tertiarySystemGroupedBackground)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .frame(width: width, height: height)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .task(id: title) {
                guard image == nil else { return }
                let loaded = await LibraryImageStore.loadImage(for: title)
                if !Task.isCancelled {
                    image = loaded
                }
            }
    }
}

private struct ArticleDetailView: View {
    let article: Article
    @State private var sections: [ArticleSection]?

    private var title: String {
        article.isSourceDirectory ? directoryTopic(article.title) : article.title
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(
                            article.isSourceDirectory ? "Resmî kurum kaynağı" : article.category,
                            systemImage: article.isSourceDirectory ? "building.columns" : FieldStyle.categoryIcon(article.categoryID)
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FieldStyle.accent)
                        Text(title)
                            .font(.system(.largeTitle, design: .serif).weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Text(article.source)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let entry = LibraryImageStore.entry(for: article.title) {
                        VStack(alignment: .leading, spacing: 7) {
                            LibraryAsyncImage(title: article.title, height: 196, cornerRadius: 16)
                            Text([entry.author, entry.license].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let sections, sections.count > 1, article.passage == nil {
                        ForEach(sections) { section in
                            readingBlock(
                                section.text,
                                heading: section.title == article.title ? nil : section.title
                            )
                            .id(section.id)
                        }
                    } else {
                        readingBlock(article.text, heading: nil)
                    }

                    sourcePanel
                }
                .fieldPage(maxWidth: 680)
            }
            .toolbar {
                if let sections, sections.count > 1 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            ForEach(sections) { section in
                                Button(section.title == article.title ? "Giriş" : section.title) {
                                    proxy.scrollTo(section.id, anchor: .top)
                                }
                            }
                        } label: {
                            Image(systemName: "list.bullet")
                        }
                        .accessibilityLabel("Bölümler")
                    }
                }
            }
        }
        .background(FieldStyle.canvas)
        .navigationTitle("Kaynak")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: article.id) {
            guard !article.isSourceDirectory, article.passage == nil else { return }
            sections = try? await KnowledgeStore.shared.sections(articleID: article.articleID)
        }
    }

    private func readingBlock(_ text: String, heading: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let heading {
                FieldHeading(title: heading)
            }
            Text(text)
                .font(.body)
                .lineSpacing(5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(17)
        .fieldPanel()
    }

    private var sourcePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let url = article.sourceURL, url.scheme == "https" || url.scheme == "http" {
                Link(destination: url) {
                    FieldRow(
                        title: article.isSourceDirectory ? "Kurum sayfasını aç" : "Yayıncı kaynağını aç",
                        detail: "İnternet bağlantısı gerekir",
                        symbol: "globe", trailing: "arrow.up.right"
                    )
                }
                .buttonStyle(.plain)
                .fieldPanel(radius: 14)
            }

            DisclosureGroup {
                VStack(alignment: .leading, spacing: 11) {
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
                    if !article.sourceChanges.isEmpty {
                        Text(article.sourceChanges)
                            .foregroundStyle(.secondary)
                    }
                    if let url = article.sourceHistoryURL {
                        Link("Katkı ve sürüm geçmişi", destination: url)
                    }
                    if let url = article.licenseURL {
                        Link("Lisans koşulları", destination: url)
                    }
                }
                .font(.subheadline)
                .padding(.top, 10)
            } label: {
                Text("Kaynak ve lisans")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(15)
            .fieldPanel(radius: 14)
        }
    }
}

struct ChatMessage: Identifiable {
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

private struct FormattedAssistantText: View {
    let raw: String

    private enum Block: Identifiable {
        case heading(id: Int, text: String)
        case bullet(id: Int, text: String)
        case paragraph(id: Int, text: String)

        var id: Int {
            switch self {
            case .heading(let id, _), .bullet(let id, _), .paragraph(let id, _): id
            }
        }
    }

    private var blocks: [Block] {
        let lines = raw.components(separatedBy: .newlines)
        var result: [Block] = []
        var id = 0
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if let headingText = stripHeadingPrefix(trimmed) {
                result.append(.heading(id: id, text: headingText))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                result.append(.bullet(id: id, text: String(trimmed.dropFirst(2))))
            } else {
                result.append(.paragraph(id: id, text: trimmed))
            }
            id += 1
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let text):
                    Text(inlineMarkdown(text))
                        .font(.subheadline.weight(.semibold))
                        .padding(.top, 2)
                        .textSelection(.enabled)
                case .bullet(_, let text):
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                            .font(.body)
                            .foregroundStyle(.secondary)
                        Text(inlineMarkdown(text))
                            .font(.body)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                    }
                case .paragraph(_, let text):
                    Text(inlineMarkdown(text))
                        .font(.body)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func stripHeadingPrefix(_ line: String) -> String? {
        guard line.hasPrefix("#") else { return nil }
        let stripped = line.drop(while: { $0 == "#" })
        guard stripped.first == " " else { return nil }
        return stripped.trimmingCharacters(in: .whitespaces)
    }

    private func inlineMarkdown(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let parsed = try? AttributedString(markdown: text, options: options) {
            return parsed
        }
        let plain = text.replacingOccurrences(of: "**", with: "")
        return AttributedString(plain)
    }
}

@MainActor
final class AssistantSession: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var streamingText = ""
    @Published var isGenerating = false
    private var request: Task<Void, Never>?
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    private func beginBackgroundWork() {
        endBackgroundWork()
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "BiTechAssistantGeneration") { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancel()
            }
        }
    }

    private func endBackgroundWork() {
        guard backgroundTaskID != .invalid else { return }
        let id = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(id)
    }

    func cancel() {
        request?.cancel()
        request = nil
        isGenerating = false
        streamingText = ""
        endBackgroundWork()
    }

    func reset() {
        cancel()
        messages.removeAll()
    }

    func regenerateLast(useAI: Bool, categoryID: String?, strictGroundedOnly: Bool = true) {
        guard !isGenerating else { return }
        if messages.last?.role == .assistant {
            messages.removeLast()
        }
        guard let lastUser = messages.last(where: { $0.role == .user }) else { return }
        let term = lastUser.text
        messages.removeLast()
        send(term, useAI: useAI, categoryID: categoryID, strictGroundedOnly: strictGroundedOnly)
    }

    func send(_ raw: String, useAI: Bool, categoryID: String?, strictGroundedOnly: Bool = true) {
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isGenerating, !term.isEmpty else { return }
        let recentTurns = messages
            .suffix(4)
            .map { msg -> String in
                if msg.role == .user {
                    return "Kullanıcı: \(String(msg.text.prefix(120)))"
                }
                let snippet = msg.answer?.generatedText
                    ?? msg.answer?.claims.first?.text
                    ?? msg.text
                return "Asistan: \(String(snippet.prefix(120)))"
            }
            .joined(separator: "\n")
        let history = recentTurns.isEmpty ? nil : recentTurns
        streamingText = ""
        isGenerating = true
        beginBackgroundWork()
        messages.append(ChatMessage(role: .user, text: term))
        request = Task { @MainActor [weak self] in
            defer {
                if let self, !Task.isCancelled {
                    self.request = nil
                    self.isGenerating = false
                    self.streamingText = ""
                    self.endBackgroundWork()
                }
            }
            do {
                let result = try await RAGEngine.answer(
                    term,
                    useAI: useAI,
                    categoryID: categoryID,
                    history: history,
                    strictGroundedOnly: strictGroundedOnly,
                    onPartial: { [weak self] partial in
                        Task { @MainActor [weak self] in
                            if let self, self.isGenerating {
                                self.streamingText = partial
                            }
                        }
                    }
                )
                try Task.checkCancellation()
                self?.messages.append(ChatMessage(role: .assistant, text: result.message, answer: result))
            } catch {
                // Cancelled requests leave the session ready for the next message.
            }
        }
    }
}

struct AssistantView: View {
    @Binding var useAI: Bool
    var strictGroundedOnly: Bool = true
    @ObservedObject var session: AssistantSession

    @State private var query = ""
    @State private var categories: [LibraryCategory] = []
    @State private var categoryID: String?
    @State private var suggestions: [String] = []
    @State private var modelBusy = false
    @State private var modelInstalled = false
    @State private var copiedMessageID: UUID?
    @FocusState private var composerFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedCategoryName: String? {
        guard let categoryID else { return nil }
        return categories.first(where: { $0.id == categoryID })?.name
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if session.messages.isEmpty && !session.isGenerating {
                        emptyState
                    } else {
                        ForEach(session.messages) { message in
                            messageBubble(message)
                                .id(message.id)
                        }
                        if session.isGenerating {
                            typingBubble
                                .id("typing-indicator")
                        }
                    }
                }
                .fieldPage(maxWidth: 690)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.messages.count) {
                scrollToBottom(proxy)
            }
            .onChange(of: session.isGenerating) {
                scrollToBottom(proxy)
            }
        }
        .background(FieldStyle.canvas)
        .navigationTitle("Asistan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !categories.isEmpty {
                    CategoryFilterMenu(categories: categories, categoryID: $categoryID)
                }
                Button {
                    session.reset()
                    query = ""
                    refreshSuggestions()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .disabled(session.messages.isEmpty && !session.isGenerating)
                .accessibilityLabel("Yeni sohbet")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            composerBar
        }
        .task(id: categoryID) {
            if categories.isEmpty,
               let available = try? await KnowledgeStore.shared.categories(),
               !Task.isCancelled {
                categories = available
                if let categoryID, !available.contains(where: { $0.id == categoryID }) {
                    self.categoryID = nil
                }
            }
            await loadSuggestions()
        }
        .task { await refreshModelStatus() }
        .onChange(of: useAI) {
            session.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            session.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelStorage.stateChangedNotification)) { note in
            let busy = (note.userInfo?["busy"] as? Bool) ?? false
            modelBusy = busy
            if busy {
                session.cancel()
            } else {
                Task { await refreshModelStatus() }
            }
        }
    }

    private func refreshSuggestions() {
        Task { @MainActor in
            await loadSuggestions()
        }
    }

    private func loadSuggestions() async {
        if let dynamic = try? await KnowledgeStore.shared.suggestedPrompts(categoryID: categoryID, limit: 3),
           !Task.isCancelled {
            suggestions = dynamic
        }
    }

    private func refreshModelStatus() async {
        modelInstalled = (try? await ModelStorage.shared.installedBytes()) != nil
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 22) {
            FieldHero(
                title: "Bir konu sor",
                detail: "Yerel kütüphaneden bir rehber veya ilgili dayanak pasajı bul.",
                status: useAI && modelInstalled ? "Yerel model etkin" : "Kütüphane araması",
                symbol: useAI && modelInstalled ? "cpu" : "books.vertical"
            ) {
                if useAI && !modelInstalled {
                    NavigationLink {
                        SettingsView(useAI: $useAI)
                    } label: {
                        Label("Model ayarları", systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FieldStyle.mint)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    FieldHeading(title: "Örnek sorular")
                        .padding(.bottom, 3)
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            send(suggestion)
                        } label: {
                            FieldRow(title: suggestion, symbol: "text.bubble", trailing: "arrow.up.right")
                                .fieldPanel(radius: 15)
                        }
                        .buttonStyle(.plain)
                        .disabled(modelBusy)
                    }
                }
            }
        }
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
                    .background(FieldStyle.forest, in: .rect(cornerRadius: 17))
                    .textSelection(.enabled)
                    .contextMenu {
                        Button {
                            UIPasteboard.general.string = message.text
                        } label: {
                            Label("Kopyala", systemImage: "doc.on.doc")
                        }
                    }
            }
        } else {
            let shareText = copyableText(for: message)
            let isLastAssistant = session.messages.last?.id == message.id
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    if let answer = message.answer {
                        assistantContent(answer)
                    } else {
                        Text(message.text)
                            .font(.body)
                            .textSelection(.enabled)
                    }
                    HStack(spacing: 14) {
                        Button {
                            copyMessage(message.id, text: shareText)
                        } label: {
                            Label(
                                copiedMessageID == message.id ? "Kopyalandı" : "Kopyala",
                                systemImage: copiedMessageID == message.id ? "checkmark" : "doc.on.doc"
                            )
                            .font(.caption)
                            .foregroundStyle(copiedMessageID == message.id ? Color.green : Color.secondary)
                        }
                        .buttonStyle(.plain)

                        ShareLink(item: shareText) {
                            Label("Paylaş", systemImage: "square.and.arrow.up")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)

                        if isLastAssistant && !session.isGenerating && !modelBusy {
                            Button {
                                session.regenerateLast(
                                    useAI: useAI,
                                    categoryID: categoryID,
                                    strictGroundedOnly: strictGroundedOnly
                                )
                            } label: {
                                Label("Yeniden oluştur", systemImage: "arrow.clockwise")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .fieldPanel()
                .contextMenu {
                    Button {
                        copyMessage(message.id, text: shareText)
                    } label: {
                        Label("Kopyala", systemImage: "doc.on.doc")
                    }
                    ShareLink(item: shareText) {
                        Label("Paylaş", systemImage: "square.and.arrow.up")
                    }
                    if isLastAssistant && !session.isGenerating && !modelBusy {
                        Button {
                            session.regenerateLast(
                                useAI: useAI,
                                categoryID: categoryID,
                                strictGroundedOnly: strictGroundedOnly
                            )
                        } label: {
                            Label("Yeniden oluştur", systemImage: "arrow.clockwise")
                        }
                    }
                }
            }
        }
    }

    private func copyMessage(_ id: UUID, text: String) {
        UIPasteboard.general.string = text
        copiedMessageID = id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            if copiedMessageID == id {
                copiedMessageID = nil
            }
        }
    }

    private func copyableText(for message: ChatMessage) -> String {
        guard let answer = message.answer else { return message.text }
        switch answer.kind {
        case .generalAI:
            return answer.generatedText ?? answer.message
        case .groundedSummary:
            let claimsText = answer.claims.map(\.text).joined(separator: "\n\n")
            return claimsText.isEmpty ? answer.message : claimsText
        case .emergencyCard:
            if let card = answer.emergencyCard {
                return "\(card.topic)\n\n\(card.text)\n\nKaynak: \(card.source)"
            }
            return answer.message
        case .sourceExcerpt:
            if let first = answer.sources.first {
                if !answer.guideSections.isEmpty {
                    let sectionsText = answer.guideSections
                        .map { "\($0.title)\n\($0.text)" }
                        .joined(separator: "\n\n")
                    return "\(first.title)\n\n\(sectionsText)"
                }
                return "\(first.title)\n\n\(first.text)"
            }
            return answer.message
        case .insufficientEvidence, .restricted, .unavailable:
            return answer.message
        }
    }

    @ViewBuilder
    private func assistantContent(_ answer: Answer) -> some View {
        switch answer.kind {
        case .generalAI:
            if let generated = answer.generatedText {
                FormattedAssistantText(raw: generated)
            }
            Text(answer.message)
                .font(.caption2)
                .foregroundStyle(.secondary)
            if !answer.sources.isEmpty {
                DisclosureGroup("İlgili kaynaklar (\(answer.sources.count))") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(answer.sources) { source in
                            sourceMeta(source: source, excerpt: nil)
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        case .groundedSummary:
            ForEach(answer.claims) { claim in
                FormattedAssistantText(raw: claim.text)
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
        case .emergencyCard:
            if let card = answer.emergencyCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.topic)
                        .font(.headline)
                    Text(card.text)
                        .font(.body)
                        .textSelection(.enabled)
                    Text("\(card.source) · \(card.reviewedAt)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Link("Yayıncı kaynağını aç", destination: card.sourceURL)
                        .font(.caption)
                }
            }
        case .sourceExcerpt:
            Text(answer.message)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let first = answer.sources.first {
                VStack(alignment: .leading, spacing: 8) {
                    Text(first.title).font(.subheadline.weight(.semibold))
                    if answer.guideSections.isEmpty {
                        Text(first.text)
                            .font(.body)
                            .textSelection(.enabled)
                    } else {
                        ForEach(answer.guideSections) { section in
                            Text(section.title)
                                .font(.subheadline.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                            Text(section.text)
                                .font(.body)
                                .textSelection(.enabled)
                        }
                    }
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
            HStack(spacing: 12) {
                NavigationLink("Tam metni oku") {
                    FullSourceView(source: source)
                }
                .font(.caption2)
                if let url = source.sourceURL, url.scheme == "https" || url.scheme == "http" {
                    Link("Kaynağı aç", destination: url)
                        .font(.caption2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private var typingBubble: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                if !session.streamingText.isEmpty {
                    FormattedAssistantText(raw: session.streamingText)
                }
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(useAI ? "Yanıt hazırlanıyor" : "Aranıyor")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .fieldPanel(radius: 14)
            Spacer(minLength: 40)
        }
    }

    private var composerBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = selectedCategoryName {
                Button {
                    categoryID = nil
                } label: {
                    Label(name, systemImage: "xmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .frame(minHeight: 44)
                        .background(FieldStyle.inset, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(name) filtresini kaldır")
            }

            if modelBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text("Model dosyası işleniyor")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .bottom, spacing: 9) {
                TextField("Bir soru yaz", text: $query, axis: .vertical)
                    .disabled(modelBusy)
                    .lineLimit(1...4)
                    .focused($composerFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minHeight: 48)
                    .fieldPanel(radius: 15)
                    .accessibilityLabel("Soru")
                    .submitLabel(.send)
                    .onSubmit { send(query) }

                if session.isGenerating {
                    Button {
                        session.cancel()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(Color(red: 0.60, green: 0.16, blue: 0.12), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Durdur")
                } else {
                    Button {
                        send(query)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.body.weight(.bold))
                            .foregroundStyle(canSend ? FieldStyle.mint : .secondary)
                            .frame(width: 48, height: 48)
                            .background(canSend ? FieldStyle.forest : FieldStyle.inset, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .accessibilityLabel("Gönder")
                }
            }
        }
        .frame(maxWidth: 690)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(FieldStyle.canvas)
        .overlay(alignment: .top) {
            Rectangle().fill(FieldStyle.line).frame(height: 1)
                .accessibilityHidden(true)
        }
    }

    private var canSend: Bool {
        !modelBusy && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        if session.isGenerating {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                proxy.scrollTo("typing-indicator", anchor: .bottom)
            }
        } else if let last = session.messages.last {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private func send(_ raw: String) {
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !modelBusy, !session.isGenerating, !term.isEmpty else { return }
        query = ""
        composerFocused = false
        session.send(term, useAI: useAI, categoryID: categoryID, strictGroundedOnly: strictGroundedOnly)
    }
}

private struct FullSourceView: View {
    let source: Article
    @State private var article: Article?
    @State private var loading = true

    var body: some View {
        Group {
            if loading {
                ProgressView("Kaynak yükleniyor")
            } else if let article {
                ArticleDetailView(article: article)
            } else {
                ContentUnavailableView("Tam metin açılamadı", systemImage: "doc.text")
            }
        }
        .task(id: source.articleID) {
            article = try? await KnowledgeStore.shared.article(id: source.articleID)
            loading = false
        }
    }
}

@MainActor
final class ModelDownloadSession: ObservableObject {
    static let shared = ModelDownloadSession()

    @Published var isBusy = false
    @Published var progress: Double?
    @Published var statusMessage: String?
    @Published var installedBytes: Int64?

    private var task: Task<Void, Never>?
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    private func beginBackgroundWork(keepAwake: Bool) {
        endBackgroundWork()
        if keepAwake {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "BiTechModelOperation") { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancel()
            }
        }
    }

    private func endBackgroundWork() {
        UIApplication.shared.isIdleTimerDisabled = false
        guard backgroundTaskID != .invalid else { return }
        let id = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(id)
    }

    func cancel() {
        task?.cancel()
        task = nil
        isBusy = false
        progress = nil
        endBackgroundWork()
    }

    func refreshInstalledBytes() async {
        do {
            installedBytes = try await ModelStorage.shared.installedBytes()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func download(preset: ModelPreset, onInstalled: @escaping @MainActor (ModelPreset, Int64) -> Void) {
        guard !isBusy else { return }
        isBusy = true
        progress = 0
        statusMessage = "\(preset.title) indiriliyor..."
        beginBackgroundWork(keepAwake: true)
        task = Task { @MainActor [weak self] in
            defer {
                if let self {
                    self.task = nil
                    self.isBusy = false
                    self.progress = nil
                    self.endBackgroundWork()
                }
            }
            do {
                let result = try await ModelStorage.shared.download(preset: preset) { value in
                    Task { @MainActor [weak self] in
                        self?.progress = value
                    }
                }
                self?.installedBytes = result.bytes
                self?.statusMessage = "\(preset.title) indirildi, doğrulandı ve etkinleştirildi."
                onInstalled(preset, result.bytes)
            } catch is CancellationError {
                self?.statusMessage = "İndirme iptal edildi."
            } catch let urlError as URLError where urlError.code == .cancelled {
                self?.statusMessage = "İndirme iptal edildi."
            } catch {
                self?.statusMessage = error.localizedDescription
            }
        }
    }

    func install(url: URL, expectedHash: String, preset: ModelPreset, onInstalled: @escaping @MainActor (ModelPreset, Int64) -> Void) {
        guard !isBusy else { return }
        isBusy = true
        progress = nil
        statusMessage = "Model dosyası doğrulanıyor..."
        beginBackgroundWork(keepAwake: true)
        task = Task { @MainActor [weak self] in
            defer {
                if let self {
                    self.task = nil
                    self.isBusy = false
                    self.endBackgroundWork()
                }
            }
            do {
                let result = try await ModelStorage.shared.install(url, expectedHash: expectedHash)
                self?.installedBytes = result.bytes
                self?.statusMessage = "Model dosyası kaydedildi."
                onInstalled(preset, result.bytes)
            } catch is CancellationError {
                self?.statusMessage = "Aktarım iptal edildi."
            } catch {
                self?.statusMessage = error.localizedDescription
            }
        }
    }

    func verify(expectedHash: String) {
        guard !isBusy else { return }
        isBusy = true
        statusMessage = "Model bütünlüğü kontrol ediliyor..."
        beginBackgroundWork(keepAwake: false)
        task = Task { @MainActor [weak self] in
            defer {
                if let self {
                    self.task = nil
                    self.isBusy = false
                    self.endBackgroundWork()
                }
            }
            do {
                let result = try await ModelStorage.shared.verifyInstalledModel(
                    expectedHash: expectedHash.count == 64 ? expectedHash : nil
                )
                self?.installedBytes = result.bytes
                let shortHash = String(result.sha256.prefix(12))
                self?.statusMessage = "Model doğrulandı (SHA-256: \(shortHash)…)."
            } catch is CancellationError {
                self?.statusMessage = "Doğrulama iptal edildi."
            } catch {
                self?.statusMessage = error.localizedDescription
            }
        }
    }

    func remove(onRemoved: @escaping @MainActor () -> Void) {
        guard !isBusy else { return }
        isBusy = true
        task = Task { @MainActor [weak self] in
            defer {
                if let self {
                    self.task = nil
                    self.isBusy = false
                }
            }
            do {
                try await ModelStorage.shared.remove()
                self?.installedBytes = nil
                self?.statusMessage = "Model dosyası kaldırıldı."
                onRemoved()
            } catch {
                self?.statusMessage = error.localizedDescription
            }
        }
    }
}

struct SettingsView: View {
    @Binding var useAI: Bool
    @AppStorage("strictGroundedOnly") private var strictGroundedOnly = true
    @AppStorage("strictGroundedOnlyUserSet") private var strictGroundedOnlyUserSet = false
    @AppStorage("selectedModelPreset") private var selectedPresetRaw = ModelPreset.qwen3_1_7B.rawValue
    @AppStorage("installedModelPreset") private var installedPresetRaw = ""
    @ObservedObject private var modelSession = ModelDownloadSession.shared
    @State private var modelStatusLoading = true
    @State private var articleCount: Int?
    @State private var categoryCount: Int?
    @State private var dbMetadata: [String: String] = [:]
    @State private var expectedHash = ModelPreset.qwen3_1_7B.sha256
    @State private var importing = false
    @State private var confirmRemove = false
    @State private var showAdvanced = false

    private var selectedPreset: ModelPreset {
        get { ModelPreset(rawValue: selectedPresetRaw) ?? .qwen3_1_7B }
        nonmutating set { selectedPresetRaw = newValue.rawValue }
    }

    private var installedPresetLabel: String {
        if let preset = ModelPreset(rawValue: installedPresetRaw) {
            return "Kurulu · \(preset.title)"
        }
        if let bytes = modelSession.installedBytes {
            if bytes == ModelPreset.qwen3_0_6B.bytes { return "Kurulu · Qwen3 0.6B Q4_K_M" }
            if bytes == ModelPreset.qwen3_1_7B.bytes { return "Kurulu · Qwen3 1.7B Q4_K_M" }
        }
        return "Kurulu"
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.0.1"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private var canImport: Bool {
        !modelSession.isBusy
            && expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).count == 64
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                FieldHero(
                    title: "Cihaz ve gizlilik",
                    detail: "Yerel modeli, bilgi paketini ve uygulama tercihlerini yönet.",
                    status: modelStatusLoading ? "Model kontrol ediliyor" : modelSession.installedBytes == nil ? "Kütüphane modu" : installedPresetLabel,
                    symbol: "lock.shield"
                ) { EmptyView() }
                localAISection
                modelSection
                librarySection
                privacySection
                aboutSection
            }
            .fieldPage(maxWidth: 680)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(FieldStyle.canvas)
        .navigationTitle("Ayarlar")
        .navigationBarTitleDisplayMode(.inline)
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
            expectedHash = selectedPreset.sha256
            if let categories = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                let roots = categories.filter { $0.parentID == nil }
                categoryCount = roots.count
                articleCount = roots.reduce(0) { $0 + $1.articleCount }
            }
            if let meta = try? await KnowledgeStore.shared.databaseMetadata(), !Task.isCancelled {
                dbMetadata = meta
            }
            defer { modelStatusLoading = false }
            await modelSession.refreshInstalledBytes()
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [UTType(filenameExtension: "gguf") ?? .data]
        ) { result in
            switch result {
            case .success(let url): install(url)
            case .failure(let error): modelSession.statusMessage = error.localizedDescription
            }
        }
    }

    private var localAISection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldHeading(title: "Asistan")
            Toggle(isOn: $useAI) {
                HStack(spacing: 12) {
                    FieldGlyph(name: "sparkles")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Yerel AI").font(.body.weight(.semibold))
                        Text(useAI
                             ? "Model kuruluysa yerel olarak yanıt üretir."
                             : "Asistan doğrudan yerel kaynakları gösterir.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
            .tint(FieldStyle.accent)
            .fieldPanel()

            if useAI {
                Toggle(isOn: Binding(
                    get: { strictGroundedOnly },
                    set: { newValue in
                        strictGroundedOnly = newValue
                        strictGroundedOnlyUserSet = true
                    }
                )) {
                    HStack(spacing: 12) {
                        FieldGlyph(name: "checkmark.shield")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Kaynaklı asistan").font(.body.weight(.semibold))
                            Text(strictGroundedOnly
                                 ? "Yalnızca yerel kaynak ve rehberlere dayalı yanıt verir."
                                 : "Genel sohbet açık · Yanıtlar kütüphane dışı olarak etiketlenir.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(14)
                .tint(FieldStyle.accent)
                .fieldPanel()
            }
        }
    }

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Yerel model",
                subtitle: "GGUF model dosyası cihazda saklanır ve yalnızca SHA-256 doğrulamasından sonra etkinleştirilir."
            )

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    iconBadge(
                        modelSession.installedBytes == nil ? "arrow.down.circle" : "checkmark.seal.fill",
                        color: modelSession.installedBytes == nil ? Color.secondary : Color.green
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Model durumu")
                            .font(.body.weight(.medium))
                        Text(modelStatusLoading ? "Kontrol ediliyor" : modelSession.installedBytes == nil ? "Kurulu değil" : installedPresetLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let installedBytes = modelSession.installedBytes {
                        Text(ByteCountFormatter.string(fromByteCount: installedBytes, countStyle: .file))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .padding(14)

                Divider()
                    .padding(.leading, 58)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Model seçimi")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("Model seçimi", selection: $selectedPresetRaw) {
                        ForEach(ModelPreset.allCases) { preset in
                            Text(preset.title).tag(preset.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(modelSession.isBusy)
                    .onChange(of: selectedPresetRaw) {
                        expectedHash = selectedPreset.sha256
                    }
                    Text(selectedPreset.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)

                Divider()
                    .padding(.leading, 58)

                Button {
                    downloadModel()
                } label: {
                    HStack(spacing: 12) {
                        iconBadge("arrow.down.circle.fill", color: Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Modeli indir (Wi-Fi)")
                                .font(.body.weight(.medium))
                                .foregroundStyle(!modelSession.isBusy ? Color.primary : Color.secondary)
                            Text("\(selectedPreset.title) · SHA-256 doğrulamalı.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(modelSession.isBusy)

                Divider()
                    .padding(.leading, 58)

                Button {
                    importing = true
                } label: {
                    HStack(spacing: 12) {
                        iconBadge("doc.badge.plus", color: Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(modelSession.installedBytes == nil ? "GGUF model dosyası seç" : "Model dosyasını değiştir")
                                .font(.body.weight(.medium))
                                .foregroundStyle(canImport ? Color.primary : Color.secondary)
                            Text("\(selectedPreset.title) · SHA-256 ile doğrulanır.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canImport)

                if modelSession.isBusy {
                    Divider()
                        .padding(.leading, 58)
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 4) {
                            if let progress = modelSession.progress {
                                Text("İndiriliyor... %\(Int(progress * 100))")
                                    .font(.body.weight(.medium))
                                ProgressView(value: progress)
                                Text("İndirme boyunca ekran açık tutulur; menü değiştirebilirsiniz.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Model işlemi sürüyor")
                                    .font(.body.weight(.medium))
                            }
                        }
                        Spacer(minLength: 8)
                        Button("İptal", role: .cancel) {
                            modelSession.cancel()
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    .padding(14)
                }

                if modelSession.installedBytes != nil {
                    Divider()
                        .padding(.leading, 58)
                    Button {
                        verify()
                    } label: {
                        HStack(spacing: 12) {
                            iconBadge("checkmark.shield", color: Color.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Doğrula")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(!modelSession.isBusy ? Color.primary : Color.secondary)
                                Text("Kurulu modelin SHA-256 özetini yeniden kontrol et.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(modelSession.isBusy)

                    Divider()
                        .padding(.leading, 58)
                    Button {
                        confirmRemove = true
                    } label: {
                        HStack(spacing: 12) {
                            iconBadge("trash", color: Color.red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Model dosyasını kaldır")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.red)
                                Text("Kütüphane ve Acil Bilgi çalışmaya devam eder.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(modelSession.isBusy)
                }
            }
            .background(cardBackground)

            if let message = modelSession.statusMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
            }

            advancedHashCard
        }
    }

    private var advancedHashCard: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showAdvanced.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    iconBadge("lock.shield", color: Color.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Gelişmiş doğrulama")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("Beklenen SHA-256 özetini görüntüleyin veya değiştirin.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showAdvanced ? 180 : 0))
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showAdvanced {
                Divider()
                    .padding(.leading, 58)
                VStack(alignment: .leading, spacing: 10) {
                    TextField("64 karakterli SHA-256", text: $expectedHash)
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(modelSession.isBusy)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    HStack {
                        Text("\(expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).count)/64 karakter")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Spacer()
                        Button("Varsayılanı kullan") {
                            expectedHash = selectedPreset.sha256
                        }
                        .font(.caption.weight(.medium))
                        .disabled(modelSession.isBusy)
                    }
                }
                .padding(14)
            }
        }
        .background(cardBackground)
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Kütüphane",
                subtitle: "Uygulamayla gelen salt okunur çevrim dışı bilgi paketi."
            )

            VStack(spacing: 0) {
                infoRow(icon: "character.book.closed", title: "Dil", value: "Türkçe")
                Divider()
                    .padding(.leading, 58)
                infoRow(
                    icon: "books.vertical",
                    title: "Toplam kayıt",
                    value: articleCount.map(String.init) ?? "—"
                )
                Divider()
                    .padding(.leading, 58)
                infoRow(
                    icon: "square.grid.2x2",
                    title: "Ana kategori",
                    value: categoryCount.map(String.init) ?? "—"
                )
                if let contentVersion = dbMetadata["content_version"] {
                    Divider()
                        .padding(.leading, 58)
                    infoRow(icon: "calendar", title: "İçerik sürümü", value: contentVersion)
                }
                if let schemaVersion = dbMetadata["schema_version"] {
                    Divider()
                        .padding(.leading, 58)
                    infoRow(icon: "cylinder.split.1x2", title: "Şema", value: "v\(schemaVersion)")
                }
            }
            .background(cardBackground)
        }
    }

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Gizlilik",
                subtitle: "Uygulama hesap gerektirmez ve verilerinizi dışarıya göndermez."
            )

            HStack(alignment: .top, spacing: 12) {
                iconBadge("lock.shield.fill", color: Color.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Veriler cihazda kalır")
                        .font(.body.weight(.medium))
                    Text("Hesap, telemetri ve sorgu geçmişi yoktur. Model ve kütüphane cihazda çalışır; yalnızca seçtiğiniz kurum bağlantıları internet bağlantısıyla açılır.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(cardBackground)
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Hakkında",
                subtitle: "Çevrim dışı bilgi ve acil durum asistanı."
            )

            VStack(spacing: 0) {
                infoRow(icon: "app.badge", title: "Uygulama", value: "Bi-Tech")
                Divider()
                    .padding(.leading, 58)
                infoRow(icon: "number", title: "Sürüm", value: appVersion)
                Divider()
                    .padding(.leading, 58)
                infoRow(icon: "wifi.slash", title: "Çalışma modu", value: "Çevrim dışı")
                Divider()
                    .padding(.leading, 58)
                NavigationLink {
                    LicensesView()
                } label: {
                    HStack(spacing: 12) {
                        iconBadge("doc.text", color: Color.accentColor)
                        Text("Üçüncü taraf lisansları")
                            .font(.body)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(cardBackground)
        }
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        FieldHeading(title: title, detail: subtitle)
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        LabeledContent {
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        } label: {
            HStack(spacing: 10) {
                FieldGlyph(name: icon)
                Text(title).font(.body)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func iconBadge(_ name: String, color: Color) -> some View {
        FieldGlyph(name: name, tint: color)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(FieldStyle.surface)
            .overlay {
                RoundedRectangle(cornerRadius: 18).strokeBorder(FieldStyle.line, lineWidth: 1)
            }
    }

    private func downloadModel() {
        let preset = selectedPreset
        modelSession.download(preset: preset) { installed, _ in
            installedPresetRaw = installed.rawValue
            expectedHash = installed.sha256
        }
    }

    private func install(_ url: URL) {
        let preset = selectedPreset
        modelSession.install(url: url, expectedHash: expectedHash, preset: preset) { installed, _ in
            installedPresetRaw = installed.rawValue
            expectedHash = installed.sha256
        }
    }

    private func verify() {
        modelSession.verify(expectedHash: expectedHash.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func remove() {
        modelSession.remove {
            installedPresetRaw = ""
        }
    }
}

private struct LicensesView: View {
    var body: some View {
        List {
            Section("Uygulama kodu") {
                licenseRow(
                    title: "Bi-Tech",
                    license: "GNU General Public License v3.0 (GPLv3)",
                    note: "Kaynak kod: github.com/Sopwit/Bi-Tech"
                )
            }

            Section("Çalışma zamanı ve model") {
                licenseRow(
                    title: "llama.cpp (b9180)",
                    license: "MIT License",
                    note: "Cihaz içi çıkarım kütüphanesi."
                )
                licenseRow(
                    title: "Qwen3 1.7B Q4_K_M",
                    license: "Apache License 2.0",
                    note: "Kullanıcı tarafından cihaza aktarılan yerel dil modeli."
                )
            }

            Section("Bilgi paketi kaynakları") {
                licenseRow(
                    title: "OpenStax (College Physics 2e, Biology 2e)",
                    license: "CC BY-NC-SA 4.0",
                    note: "Yalnızca kütüphane araması ve yerel görüntüleme için kullanılır; model bağlamına eklenmez."
                )
                licenseRow(
                    title: "Türkçe Vikipedi",
                    license: "CC BY-SA 4.0",
                    note: "Makale bazlı kaynak ve revizyon bağlantıları ilgili kayıt içinde yer alır."
                )
                licenseRow(
                    title: "Bi-Tech Pratik Rehberler ve Hikâyeler",
                    license: "Bi-Tech Özgün Rehber",
                    note: "Uzman onaylı acil tıbbi protokol değildir."
                )
                licenseRow(
                    title: "Bi-Tech Okuma Kitaplığı",
                    license: "Bi-Tech özgün okuma metni",
                    note: "Bi-Tech Okuma Kitaplığı'ndaki özgün Türkçe okuma metinleri; başlık araması, yazı boyutu ve tema seçenekleriyle okunur."
                )
            }

            Section("Kütüphane görselleri") {
                licenseRow(
                    title: "Wikimedia Commons / Vikipedi",
                    license: "Görsel bazlı lisanslar",
                    note: "\(LibraryImageStore.totalEntries) kayıt, \(LibraryImageStore.uniqueFiles) tekil dosya. Her görselin lisans ve yazar bilgisi ilgili makale ayrıntısında ve manifest.json dosyasında yer alır."
                )
            }
        }
        .scrollContentBackground(.hidden)
        .background(FieldStyle.canvas)
        .navigationTitle("Lisanslar")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func licenseRow(title: String, license: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.body.weight(.medium))
            Text(license)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(note)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
