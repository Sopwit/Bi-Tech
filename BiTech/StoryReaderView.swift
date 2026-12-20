import SwiftUI

struct ReadingShelfView: View {
    @State private var entries: [Article] = []
    @State private var query = ""
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        let results = entries.matchingReadingTitles(query)
        Group {
            if loading {
                ProgressView("Okumalar yükleniyor")
            } else if failed {
                ContentUnavailableView {
                    Label("Okumalar açılamadı", systemImage: "book.closed")
                } actions: {
                    Button("Yeniden dene") { Task { await load() } }
                }
            } else if entries.isEmpty {
                ContentUnavailableView("Henüz okuma yok", systemImage: "book.closed")
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(results) { article in
                            NavigationLink {
                                StoryReaderView(article: article)
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "book.closed")
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(Color.accentColor)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(article.readingTitle)
                                            .font(.system(.headline, design: .serif))
                                            .foregroundStyle(.primary)
                                        Text(article.readingGenre)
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
                                .padding(16)
                                .background(
                                    Color(uiColor: .secondarySystemGroupedBackground),
                                    in: .rect(cornerRadius: 14)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 620)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Hikâyeler ve okuma")
        .searchable(text: $query, prompt: "Başlık ara")
        .task { await load() }
    }

    private func load() async {
        loading = true
        do {
            let results = try await KnowledgeStore.shared.search("", categoryID: Article.readingCategoryID)
            try Task.checkCancellation()
            entries = results
            failed = false
        } catch is CancellationError {
            return
        } catch {
            failed = true
        }
        loading = false
    }
}

struct StoryReaderView: View {
    let article: Article
    private let paragraphs: [String]

    @AppStorage("reader.theme") private var theme: ReadingTheme = .system
    @AppStorage("reader.textSize") private var textSize: ReadingTextSize = .regular
    @AppStorage private var savedParagraph: Int
    @ScaledMetric(relativeTo: .body) private var baseSize = 19.0
    @State private var visibleParagraph: Int?
    @State private var didRestorePosition = false

    init(article: Article) {
        self.article = article
        paragraphs = article.text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let key = article.sourceURL?.absoluteString ?? article.title
        _savedParagraph = AppStorage(wrappedValue: 0, "reader.position.\(key).\(article.revision)")
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(article.readingTitle)
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    if !article.authors.isEmpty {
                        Text(article.authors)
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryInk)
                    }
                }
                .padding(.bottom, 10)
                .id(-1)

                ForEach(paragraphs.indices, id: \.self) { index in
                    Text(paragraphs[index])
                        .font(.system(size: baseSize * textSize.scale, design: .serif))
                        .lineSpacing(baseSize * 0.35)
                        .textSelection(.enabled)
                        .id(index)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    Text(article.source)
                    Text(article.license)
                }
                .font(.footnote)
                .foregroundStyle(theme.secondaryInk)
                .padding(.top, 10)
                .id(paragraphs.count)
            }
            .scrollTargetLayout()
            .foregroundStyle(theme.ink)
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 48)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition(id: $visibleParagraph, anchor: .top)
        .background(theme.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(theme.paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(theme.colorScheme, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Yazı boyutu", selection: $textSize) {
                        ForEach(ReadingTextSize.allCases, id: \.self) { size in
                            Text(size.rawValue).tag(size)
                        }
                    }
                    Picker("Okuma teması", selection: $theme) {
                        ForEach(ReadingTheme.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel("Okuma ayarları")
            }
        }
        .onAppear {
            guard !didRestorePosition else { return }
            if savedParagraph > 0, paragraphs.indices.contains(savedParagraph) {
                visibleParagraph = savedParagraph
            }
            didRestorePosition = true
        }
        .onChange(of: visibleParagraph) { _, paragraph in
            guard didRestorePosition, let paragraph else { return }
            savedParagraph = min(max(0, paragraph), max(0, paragraphs.count - 1))
        }
    }
}

private enum ReadingTextSize: String, CaseIterable {
    case compact = "Küçük"
    case regular = "Orta"
    case large = "Büyük"

    var scale: Double {
        switch self {
        case .compact: 0.9
        case .regular: 1
        case .large: 1.2
        }
    }
}

private enum ReadingTheme: String, CaseIterable {
    case system = "Sistem"
    case warm = "Sıcak kâğıt"
    case night = "Gece"

    var paper: Color {
        switch self {
        case .system: Color(uiColor: .systemBackground)
        case .warm: Color(red: 0.98, green: 0.94, blue: 0.87)
        case .night: Color(red: 0.09, green: 0.11, blue: 0.13)
        }
    }

    var ink: Color {
        switch self {
        case .system: .primary
        case .warm: Color(red: 0.23, green: 0.17, blue: 0.12)
        case .night: Color(red: 0.91, green: 0.92, blue: 0.93)
        }
    }

    var secondaryInk: Color {
        self == .system ? .secondary : ink.opacity(0.78)
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .warm: .light
        case .night: .dark
        }
    }
}

extension Article {
    private static let readingGenres = [
        "Kısa hikâye", "Deneme", "Gezi yazısı", "Mektup", "Bilim yazısı", "Anlatı", "Öykü"
    ]

    private var readingGenrePrefix: String? {
        Self.readingGenres.first { title.hasPrefix("\($0): ") }
    }

    var readingGenre: String { readingGenrePrefix ?? "Deneme" }

    var readingTitle: String {
        guard let prefix = readingGenrePrefix else { return title }
        return String(title.dropFirst(prefix.count + 2))
    }
}

extension Array where Element == Article {
    func matchingReadingTitles(_ query: String) -> [Article] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? self : filter {
            $0.readingTitle.localizedStandardContains(term) || $0.readingGenre.localizedStandardContains(term)
        }
    }
}
