import SwiftUI
import UniformTypeIdentifiers
import UIKit

@main
struct BiTechApp: App {
    @StateObject private var assistantSession = AssistantSession()
    @AppStorage("localAIEnabled") private var localAIEnabled = true
    @AppStorage("strictGroundedOnly") private var strictGroundedOnly = false

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    HomeView(useAI: $localAIEnabled)
                }
                .tabItem { Label("Ana Sayfa", systemImage: "house") }

                NavigationStack {
                    AssistantView(
                        useAI: localAIEnabled,
                        strictGroundedOnly: strictGroundedOnly,
                        session: assistantSession
                    )
                }
                    .tabItem { Label("Asistan", systemImage: "bubble.left") }

                NavigationStack { EmergencyView() }
                    .tabItem { Label("Acil Bilgi", systemImage: "cross.case") }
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
    @Binding var useAI: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var rootCategories: [LibraryCategory] = []
    @State private var loading = true

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                NavigationLink {
                    LibraryView(startWithSearch: true)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        Text("Kütüphanede ara")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Kütüphanede ara")

                readingShelfLink

                VStack(alignment: .leading, spacing: 12) {
                    Text("Kategoriler")
                        .font(.headline)

                    if loading && rootCategories.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(rootCategories.filter { $0.id != Article.readingCategoryID }) { category in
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
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Bi-Tech")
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
            if rootCategories.isEmpty {
                loading = true
            }
            if let categories = try? await KnowledgeStore.shared.categories(), !Task.isCancelled {
                rootCategories = categories.filter { $0.parentID == nil }
            }
            loading = false
        }
    }

    private var readingShelfLink: some View {
        NavigationLink {
            ReadingShelfView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 46, height: 46)
                    .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Hikâyeler ve okuma")
                        .font(.system(.headline, design: .serif))
                        .foregroundStyle(.primary)
                    if let collection = rootCategories.first(where: { $0.id == Article.readingCategoryID }) {
                        Text("\(collection.articleCount) okuma")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func categoryCard(_ category: LibraryCategory) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: categorySymbol(category.id))
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text(category.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
            Spacer(minLength: 0)
            Text("\(category.articleCount) kayıt")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, minHeight: 98, alignment: .topLeading)
        .padding(14)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func categorySymbol(_ id: String) -> String {
        switch id {
        case "communication": return "antenna.radiowaves.left.and.right"
        case "disasters": return "cloud.bolt.rain"
        case "first-aid": return "cross.case"
        case "hygiene": return "drop"
        case "preparedness": return "backpack"
        case "safety": return "shield"
        case "survival": return "location.north.line"
        case "technical": return "wrench.and.screwdriver"
        default: return "folder"
        }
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

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        emergencyCallCard
                        guidanceNote
                    }
                    guidesSection {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo("official-sources", anchor: .top)
                        }
                    }
                    if !directories.isEmpty {
                        directorySection
                            .id("official-sources")
                    }
                }
                .padding(16)
            }
        }
        .background(Color(.systemGroupedBackground))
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
        default: return nil
        }
    }

    @ViewBuilder
    private var emergencyCallCard: some View {
        let number = Self.regionalEmergencyNumber(for: Locale.current.region?.identifier)
        if let number, let emergencyURL = URL(string: "tel:\(number)") {
            Link(destination: emergencyURL) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(.white.opacity(0.22))
                            .frame(width: 48, height: 48)
                        Image(systemName: "phone.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(number) Acil Çağrı")
                            .font(.title3.bold())
                        Text("Hayati tehlike varsa doğrudan ara")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "phone.arrow.up.right")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .padding(16)
                .background(
                    LinearGradient(
                        colors: [Color.red, Color(red: 0.68, green: 0.07, blue: 0.07)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(number) Acil Çağrı Merkezi'ni ara")
        } else {
            HStack(spacing: 12) {
                Image(systemName: "phone.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Yerel Acil Yardım")
                        .font(.title3.bold())
                    Text("Hayati tehlike varsa bölgenizdeki acil yardım hizmetine ulaşın")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.88))
                }
                Spacer(minLength: 8)
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(
                LinearGradient(
                    colors: [Color.red, Color(red: 0.68, green: 0.07, blue: 0.07)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
        }
    }

    private var guidanceNote: some View {
        let number = Self.regionalEmergencyNumber(for: Locale.current.region?.identifier)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(
                number.map { "Hayati tehlike varsa beklemeden \($0) numarasını arayın. Rehberler ve kurum dizini çevrim dışı görüntülenir; kurum sayfalarına gitmek için internet bağlantısı gerekir." }
                ?? "Hayati tehlike varsa bölgenizdeki acil yardım hizmetine ulaşın. Rehberler ve kurum dizini çevrim dışı görüntülenir; kurum sayfalarına gitmek için internet bağlantısı gerekir."
            )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func guidesSection(scrollToSources: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Onaylı rehberler",
                subtitle: "Bölgenize uygun, uzman incelemesinden geçmiş ve geçerliliği doğrulanmış acil durum yönergeleri."
            )

            if loading && cards.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rehberler kontrol ediliyor")
                            .font(.subheadline.weight(.medium))
                        Text("Bölgenize uygun onaylı kartlar aranıyor.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(14)
                .background(cardBackground)
            } else if cards.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color.secondary.opacity(0.12))
                                .frame(width: 40, height: 40)
                            Image(systemName: "checkmark.shield")
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Bu bölge için onaylı rehber henüz yayımlanmadı")
                                .font(.subheadline.weight(.semibold))
                            Text("Rehberler yalnızca uzman incelemesi ve geçerlilik kontrolünden sonra gösterilir. Acil durumda 112'yi arayın; hazırlık ve güvenlik bilgileri için resmî kurum kaynaklarına başvurun.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !directories.isEmpty {
                        Button(action: scrollToSources) {
                            HStack(spacing: 8) {
                                Image(systemName: "building.columns")
                                Text("Resmî kaynaklara git")
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Image(systemName: "arrow.down")
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                Color.accentColor.opacity(0.1),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .background(cardBackground)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        if index > 0 {
                            Divider()
                                .padding(.leading, 58)
                        }
                        NavigationLink {
                            EmergencyCardDetail(card: card)
                                .navigationTitle(card.topic)
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(Color.red.opacity(0.12))
                                        .frame(width: 34, height: 34)
                                    Image(systemName: "cross.case.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(.red)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.topic)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(card.source)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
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
                }
                .background(cardBackground)
            }
        }
    }

    private var directorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Resmî kaynaklar",
                subtitle: "AFAD, Türk Kızılay ve Sağlık Bakanlığı tarafından yayımlanan ilk yardım, güvenlik ve afet hazırlığı sayfaları. Açmak için internet bağlantısı gerekir."
            )

            VStack(spacing: 0) {
                ForEach(Array(directories.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Divider()
                            .padding(.leading, 58)
                    }
                    NavigationLink {
                        ArticleDetailView(article: item)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.12))
                                    .frame(width: 34, height: 34)
                                Image(systemName: "building.columns")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.accentColor)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.source)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                Text(directoryTopic(item.title))
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                Text(item.text)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .padding(.top, 2)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(cardBackground)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "globe")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Bağlantılar cihazdaki resmî kurum dizininden gelir. Kurum sayfası tarayıcıda açılır.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
    }
}

private struct EmergencyCardDetail: View {
    let card: EmergencyCard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Uzman onaylı acil rehber", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                    Text(card.topic)
                        .font(.title2.bold())
                    Text(card.text)
                        .font(.body)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )

                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Kaynak ve güven bilgisi")
                            .font(.headline)
                        Text("Bu rehber, yayıncı kaynağı ve uzman inceleme kaydıyla birlikte sunulur.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 0) {
                        infoRow("Kaynak", card.source)
                        Divider()
                        infoRow("Revizyon", card.sourceRevision)
                        Divider()
                        infoRow("Lisans", card.license)
                        Divider()
                        infoRow("İnceleme", card.reviewedAt)
                        Divider()
                        infoRow("Geçerlilik", card.expiresAt)
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )

                    Link(destination: card.sourceURL) {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Yayıncı kaynağını aç")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("Resmî kaynağı tarayıcıda açar · İnternet gerekir")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color(.secondarySystemGroupedBackground))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.caption.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

struct LibraryView: View {
    private struct SearchScope: Equatable {
        let query: String
        let categoryID: String?
    }

    private let initialCategoryID: String?
    private let startWithSearch: Bool
    @State private var categories: [LibraryCategory] = []
    @State private var categoryID: String?
    @State private var query = ""
    @State private var searchPresented = false
    @State private var articles: [Article] = []
    @State private var failed = false
    @State private var loading = true

    init(initialCategoryID: String? = nil, startWithSearch: Bool = false) {
        self.initialCategoryID = initialCategoryID
        self.startWithSearch = startWithSearch
        _categoryID = State(initialValue: initialCategoryID)
        _searchPresented = State(initialValue: startWithSearch)
    }

    private var selectedCategoryName: String? {
        guard let categoryID else { return nil }
        return categories.first(where: { $0.id == categoryID })?.name
    }

    var body: some View {
        let scope = SearchScope(query: query, categoryID: categoryID)
        Group {
            if loading && articles.isEmpty {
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
                            HStack(spacing: 8) {
                                Image(systemName: "tag")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(name)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Button("Temizle") {
                                    categoryID = nil
                                }
                                .font(.caption)
                            }
                        }
                    }

                    Section {
                        ForEach(articles) { article in
                            NavigationLink {
                                if article.isReadingEntry {
                                    StoryReaderView(article: article)
                                } else {
                                    ArticleDetailView(article: article)
                                }
                            } label: {
                                HStack(alignment: .center, spacing: 10) {
                                    if LibraryImageStore.entry(for: article.title) != nil {
                                        LibraryAsyncImage(title: article.title, width: 44, height: 44, cornerRadius: 8)
                                    } else if article.isSourceDirectory {
                                        Image(systemName: "building.columns")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .frame(width: 24)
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
        .searchable(text: $query, isPresented: $searchPresented, prompt: "Türkçe bilgi ara")
        .navigationTitle("Kütüphane")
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

    var body: some View {
        let imageEntry = LibraryImageStore.entry(for: article.title)
        List {
            if let entry = imageEntry {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        LibraryAsyncImage(title: article.title, height: 200, cornerRadius: 12)
                        HStack(spacing: 4) {
                            Text("Görsel: \(entry.license)")
                            if let author = entry.author, !author.isEmpty {
                                Text("· \(author)")
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }

            Section {
                if article.isSourceDirectory {
                    Label("Resmî kurum kaynağı", systemImage: "building.columns")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Text(article.text)
                    .font(.body)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                if article.isSourceDirectory {
                    Text("Bu kayıt kurumun resmî sayfasına yönlendirir. Ayrıntılı içerik için aşağıdaki bağlantıyı açın; internet bağlantısı gerekir.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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

            let hasWebSource = article.sourceURL.map { $0.scheme == "https" || $0.scheme == "http" } ?? false
            if hasWebSource || article.sourceHistoryURL != nil || article.licenseURL != nil {
                Section("Bağlantılar") {
                    if let url = article.sourceURL, url.scheme == "https" || url.scheme == "http" {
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
        .navigationTitle(article.isSourceDirectory ? directoryTopic(article.title) : article.title)
        .navigationBarTitleDisplayMode(.inline)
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

    func cancel() {
        request?.cancel()
        request = nil
        isGenerating = false
        streamingText = ""
    }

    func reset() {
        cancel()
        messages.removeAll()
    }

    func send(_ raw: String, useAI: Bool, categoryID: String?, strictGroundedOnly: Bool = false) {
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
        messages.append(ChatMessage(role: .user, text: term))
        request = Task { @MainActor [weak self] in
            defer {
                if let self, !Task.isCancelled {
                    self.request = nil
                    self.isGenerating = false
                    self.streamingText = ""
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
    let useAI: Bool
    var strictGroundedOnly: Bool = false
    @ObservedObject var session: AssistantSession

    @State private var query = ""
    @State private var categories: [LibraryCategory] = []
    @State private var categoryID: String?
    @State private var suggestions: [String] = []
    @State private var modelBusy = false
    @FocusState private var composerFocused: Bool

    private var selectedCategoryName: String? {
        guard let categoryID else { return nil }
        return categories.first(where: { $0.id == categoryID })?.name
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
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
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.messages.count) {
                scrollToBottom(proxy)
            }
            .onChange(of: session.isGenerating) {
                scrollToBottom(proxy)
            }
            .onChange(of: session.streamingText) {
                if session.isGenerating && !session.streamingText.isEmpty {
                    proxy.scrollTo("typing-indicator", anchor: .bottom)
                }
            }
        }
        .background(Color(.systemBackground))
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
        .onChange(of: useAI) {
            session.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            session.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            session.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelStorage.stateChangedNotification)) { note in
            let busy = (note.userInfo?["busy"] as? Bool) ?? false
            modelBusy = busy
            if busy {
                session.cancel()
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

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(.system(size: 34))
                .foregroundStyle(.tertiary)
            VStack(spacing: 4) {
                Text(useAI ? "Yerel asistan hazır" : "Yerel AI kapalı")
                    .font(.headline)
                Text(useAI
                     ? "Yanıtlar yerel kütüphaneden doğrulanır."
                     : "Sorular doğrudan yerel kaynaklardan aranır.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if !suggestions.isEmpty {
                VStack(spacing: 8) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            send(suggestion)
                        } label: {
                            Text(suggestion)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    Color(.secondarySystemBackground),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        refreshSuggestions()
                    } label: {
                        Label("Farklı öneriler", systemImage: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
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
            HStack(spacing: 12) {
                NavigationLink("Tüm kaynağı gör") {
                    ArticleDetailView(article: source)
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
                if session.streamingText.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(useAI ? "Yanıt hazırlanıyor" : "Aranıyor")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    FormattedAssistantText(raw: session.streamingText)
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Yazıyor...")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Spacer(minLength: 40)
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

            if modelBusy {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Model dosyası işleniyor, lütfen bekleyin...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("Soru yaz", text: $query, axis: .vertical)
                    .disabled(modelBusy)
                    .lineLimit(1...4)
                    .focused($composerFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .submitLabel(.send)
                    .onSubmit {
                        send(query)
                    }

                if session.isGenerating {
                    Button {
                        session.cancel()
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
        !modelBusy && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        if session.isGenerating {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("typing-indicator", anchor: .bottom)
            }
        } else if let last = session.messages.last {
            withAnimation(.easeOut(duration: 0.2)) {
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

struct SettingsView: View {
    @Binding var useAI: Bool
    @AppStorage("strictGroundedOnly") private var strictGroundedOnly = false
    @State private var installedBytes: Int64?
    @State private var articleCount: Int?
    @State private var categoryCount: Int?
    @State private var dbMetadata: [String: String] = [:]
    @State private var expectedHash = ModelStorage.recommendedSHA256
    @State private var importing = false
    @State private var confirmRemove = false
    @State private var operation: Task<Void, Never>?
    @State private var message: String?
    @State private var showAdvanced = false

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.0.1"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private var canImport: Bool {
        operation == nil
            && expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).count == 64
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                localAISection
                modelSection
                librarySection
                privacySection
                aboutSection
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.systemGroupedBackground))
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
            if let meta = try? await KnowledgeStore.shared.databaseMetadata(), !Task.isCancelled {
                dbMetadata = meta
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

    private var localAISection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                "Yerel AI",
                subtitle: "Kaynaklı yanıtların cihazda üretilmesini açıp kapatın."
            )

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    iconBadge("sparkles", color: Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Yerel AI")
                            .font(.body.weight(.medium))
                        Text(useAI
                             ? "Açık · Yanıtlar cihazda ve kaynaklara dayalı üretilir."
                             : "Kapalı · Asistan yalnızca yerel kaynakları listeler.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Toggle("", isOn: $useAI)
                        .labelsHidden()
                        .tint(.accentColor)
                        .accessibilityLabel("Yerel AI")
                }
                .padding(14)

                if useAI {
                    Divider()
                        .padding(.leading, 58)
                    HStack(spacing: 12) {
                        iconBadge("checkmark.shield", color: Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Katı kaynak modu")
                                .font(.body.weight(.medium))
                            Text(strictGroundedOnly
                                 ? "Açık · Yalnızca ikinci doğrulamadan geçen kısa özetler gösterilir."
                                 : "Kapalı · Model sohbet bağlamıyla adım adım yardımcı olur.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Toggle("", isOn: $strictGroundedOnly)
                            .labelsHidden()
                            .tint(.accentColor)
                            .accessibilityLabel("Katı kaynak modu")
                    }
                    .padding(14)
                }
            }
            .background(cardBackground)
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
                        installedBytes == nil ? "arrow.down.circle" : "checkmark.seal.fill",
                        color: installedBytes == nil ? Color.secondary : Color.green
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Model durumu")
                            .font(.body.weight(.medium))
                        Text(installedBytes == nil ? "Kurulu değil" : "Kurulu")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let installedBytes {
                        Text(ByteCountFormatter.string(fromByteCount: installedBytes, countStyle: .file))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .padding(14)

                Divider()
                    .padding(.leading, 58)

                Button {
                    importing = true
                } label: {
                    HStack(spacing: 12) {
                        iconBadge("doc.badge.plus", color: Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(installedBytes == nil ? "GGUF model dosyası seç" : "Model dosyasını değiştir")
                                .font(.body.weight(.medium))
                                .foregroundStyle(canImport ? Color.primary : Color.secondary)
                            Text("Qwen3 1.7B Q4_K_M · Önerilen dosya SHA-256 ile doğrulanır.")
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

                if let operation {
                    Divider()
                        .padding(.leading, 58)
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("İşleniyor...")
                                .font(.body.weight(.medium))
                            Text("Dosya kopyalanıyor ve doğrulanıyor.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button("İptal", role: .cancel) {
                            operation.cancel()
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    .padding(14)
                }

                if installedBytes != nil {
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
                                    .foregroundStyle(operation == nil ? Color.primary : Color.secondary)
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
                    .disabled(operation != nil)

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
                    .disabled(operation != nil)
                }
            }
            .background(cardBackground)

            if let message {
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
                        .disabled(operation != nil)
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
                            expectedHash = ModelStorage.recommendedSHA256
                        }
                        .font(.caption.weight(.medium))
                        .disabled(operation != nil)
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
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            iconBadge(icon, color: Color.accentColor)
            Text(title)
                .font(.body)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func iconBadge(_ name: String, color: Color) -> some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.12))
                .frame(width: 34, height: 34)
            Image(systemName: name)
                .font(.subheadline)
                .foregroundStyle(color)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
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

    private func verify() {
        let hash = expectedHash.trimmingCharacters(in: .whitespacesAndNewlines)
        message = nil
        operation = Task { @MainActor in
            defer { operation = nil }
            do {
                let result = try await ModelStorage.shared.verifyInstalledModel(
                    expectedHash: hash.count == 64 ? hash : nil
                )
                installedBytes = result.bytes
                let shortHash = String(result.sha256.prefix(12))
                message = "Model doğrulandı (SHA-256: \(shortHash)…)."
            } catch is CancellationError {
                message = "Doğrulama iptal edildi."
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
