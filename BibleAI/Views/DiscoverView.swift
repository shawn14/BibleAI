import SwiftUI

/// Swipe through verses chosen by topic. Anything here opens in its chapter with one tap.
struct DiscoverView: View {
    let openInBible: (ReadingPlace) -> Void
    var isActive = true
    @StateObject private var highlights = HighlightService.shared
    @AppStorage(ReaderEdition.preferenceKey) private var editionName = ReaderEdition.kjv.rawValue
    @AppStorage("reader.useSerif") private var useSerif = true
    @AppStorage("reader.textSize") private var textSize = 28.0
    @ScaledMetric(relativeTo: .title2) private var scaledSize = 28.0
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var topic = DiscoverTopic.forYou
    @State private var loadedTopic: DiscoverTopic?
    @State private var verses: [BibleVerse] = []
    @State private var visibleID: String?
    @State private var today: ReadingPlace?
    @State private var study: BibleVerse?
    @State private var share: BibleVerse?
    @State private var pendingRemoval: Highlight?

    private var edition: ReaderEdition { ReaderEdition(rawValue: editionName) ?? .kjv }
    private var current: BibleVerse? { verses.first { $0.passageID == visibleID } ?? verses.first }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topics
                if verses.isEmpty {
                    ContentUnavailableView("Discover isn’t available", systemImage: "book.closed",
                                           description: Text("Your Bible is still in The Bible tab."))
                } else {
                    feed
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: "\(topic.rawValue).\(editionName)") { load() }
            .onChange(of: scenePhase) { _, phase in
                // A new day brings a new verse of the day.
                if phase == .active, topic == .forYou, today != DiscoverFeed.verseOfTheDay() { load(keepingPlace: false) }
            }
            .onChange(of: visibleID) { _, id in if isActive, let id { StreakStore.shared.recordVerse(id) } }
            .sheet(item: $study) { VerseStudySheet(verse: $0) }
            .sheet(item: $share) { ScriptureShareView(verse: $0) }
            .confirmationDialog("Remove this saved verse and its note?",
                                isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                                titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    if let pendingRemoval { highlights.removeHighlight(id: pendingRemoval.id) }
                    pendingRemoval = nil
                }
                Button("Cancel", role: .cancel) { pendingRemoval = nil }
            }
        }
    }

    private var topics: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DiscoverTopic.allCases) { item in
                    Button { topic = item } label: {
                        Text(item.rawValue).font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14).frame(minHeight: 36)
                            .foregroundStyle(topic == item ? Color(.systemBackground) : .primary)
                            .background(topic == item ? Color.primary : Color(.secondarySystemBackground), in: Capsule())
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(topic == item ? .isSelected : [])
                    .accessibilityIdentifier("discover.topic.\(item.rawValue)")
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var feed: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(verses, id: \.passageID) { verse in
                        page(verse).frame(minHeight: geometry.size.height).id(verse.passageID)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $visibleID, anchor: .center)
            .accessibilityIdentifier("discover.feed")
            .overlay(alignment: .trailing) { if let current { actions(for: current) } }
        }
    }

    private func page(_ verse: BibleVerse) -> some View {
        VStack(spacing: 24) {
            Spacer(minLength: 20)
            if topic == .forYou, verse.place == today {
                Label("Verse of the day", systemImage: "sun.max")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityIdentifier("discover.today")
            }
            Text(verse.reference).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Button { study = verse } label: {
                Text(verse.text)
                    .font(.system(size: scaledSize * textSize / 28 * (sizeClass == .regular ? 1.6 : 1),
                                  design: useSerif ? .serif : .default))
                    .multilineTextAlignment(.center).lineSpacing(7)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.primary).frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(verse.reference). \(verse.text)")
            .accessibilityHint("Opens verse study")
            .accessibilityIdentifier("discover.verse.\(verse.passageID)")
            .frame(maxWidth: sizeClass == .regular ? 820 : .infinity)
            Text(edition.name).font(.caption).foregroundStyle(.tertiary)
            Button { openInBible(verse.place) } label: {
                Label("Read in context", systemImage: "text.book.closed").font(.subheadline.weight(.medium)).frame(minHeight: 44)
            }
            .accessibilityIdentifier("discover.context.\(verse.passageID)")
            Spacer(minLength: 20)
        }
        .padding(.leading, 28).padding(.trailing, 60)
        .frame(maxWidth: .infinity)
    }

    private func actions(for verse: BibleVerse) -> some View {
        let saved = highlights.getHighlight(book: verse.book, chapter: verse.chapter, verse: verse.verse, translation: verse.translation)
        return VStack(spacing: 8) {
            Button {
                if let saved { pendingRemoval = saved }
                else { highlights.addHighlight(book: verse.book, chapter: verse.chapter, verse: verse.verse,
                                               verseText: verse.text, translation: verse.translation, color: .yellow) }
            } label: {
                Image(systemName: saved == nil ? "heart" : "heart.fill")
                    .foregroundStyle(saved == nil ? Color.primary : Color.red).frame(width: 44, height: 44)
            }
            .accessibilityLabel(saved == nil ? "Save Verse" : "Remove Saved Verse")
            .accessibilityIdentifier("discover.save")
            Button { study = verse } label: { Image(systemName: "text.magnifyingglass").frame(width: 44, height: 44) }
                .accessibilityLabel("Study Verse").accessibilityIdentifier("discover.study")
            Button { share = verse } label: { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                .accessibilityLabel("Share Verse").accessibilityIdentifier("discover.share")
        }
        .font(.system(size: sizeClass == .regular ? 28 : 22))
        .foregroundStyle(.primary)
        .padding(.trailing, 10)
    }

    private func load(keepingPlace: Bool = true) {
        guard let bible = ScriptureDatabase.shared else { return }
        let place = keepingPlace && loadedTopic == topic ? visibleID : nil
        loadedTopic = topic
        today = DiscoverFeed.verseOfTheDay()
        verses = DiscoverFeed.order(for: topic).compactMap { bible.verse(at: $0, edition: edition) }
        // Switching translation keeps the verse on screen. A new topic starts at its first verse.
        visibleID = (verses.first { $0.passageID == place } ?? verses.first)?.passageID
    }
}
