import SwiftUI

struct PassagePickerView: View {
    var edition: ReaderEdition = .preferred()
    let onSelect: (ReadingPlace) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var opening = false
    @State private var error: String?
    @State private var found = ScriptureDatabase.SearchResults(verses: [], total: 0)
    @State private var searching = false

    private var books: [BibleBookInfo] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return BibleBookInfo.allBooks.filter { term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let reference = VerseParser.shared.parseReference(query) {
                    Section("Passage") {
                        Button { open(ReadingPlace(book: reference.book, chapter: reference.chapter,
                                                   verse: reference.verse ?? 1)) } label: {
                            Label(reference.displayString, systemImage: "arrow.right.circle")
                        }
                        .accessibilityIdentifier("passage.openReference")
                    }
                }
                if query.isEmpty {
                    Section("Start Here") {
                        passage("The Beginning", subtitle: "Genesis 1", place: .beginning)
                        passage("The Life of Jesus", subtitle: "John 1",
                                place: ReadingPlace(book: "John", chapter: 1, verse: 1))
                        passage("A Moment of Peace", subtitle: "Psalm 23",
                                place: ReadingPlace(book: "Psalms", chapter: 23, verse: 1))
                    }
                }
                if !found.verses.isEmpty {
                    Section {
                        ForEach(found.verses) { verse in
                            Button { open(verse.place) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verse.reference).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text(verse.text).font(.system(.subheadline, design: .serif))
                                        .foregroundStyle(.secondary).lineLimit(3)
                                }
                            }
                            .accessibilityIdentifier("passage.result.\(verse.passageID)")
                        }
                    } header: {
                        Text(found.total == 1 ? "1 verse in the \(edition.rawValue)"
                             : "\(found.total.formatted()) verses in the \(edition.rawValue)")
                    } footer: {
                        if found.total > found.verses.count {
                            Text("Showing the first \(found.verses.count). Add a word to narrow the search.")
                        }
                    }
                }
                ForEach([Testament.old, Testament.new], id: \.self) { testament in
                    let matches = books.filter { $0.testament == testament }
                    if !matches.isEmpty {
                        Section(testament.rawValue) {
                            ForEach(matches, id: \.name) { book in
                                NavigationLink(book.name) {
                                    List(1...book.chapterCount, id: \.self) { chapter in
                                        Button("Chapter \(chapter)") {
                                            open(ReadingPlace(book: book.name, chapter: chapter, verse: 1))
                                        }
                                        .accessibilityIdentifier("passage.\(book.abbreviation).\(chapter)")
                                    }
                                    .listStyle(.plain)
                                    .navigationTitle(book.name)
                                }
                            }
                        }
                    }
                }
                if books.isEmpty && found.verses.isEmpty && !searching && VerseParser.shared.parseReference(query) == nil {
                    ContentUnavailableView.search(text: query)
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Reference or words, such as John 3:16")
            .task(id: query) { await search() }
            .autocorrectionDisabled()
            .navigationTitle("Find a Passage")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .disabled(opening)
            .overlay { if opening { ProgressView("Opening passage…") } }
            .alert("Couldn't Open Passage", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private func passage(_ title: String, subtitle: String, place: ReadingPlace) -> some View {
        Button { open(place) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).foregroundStyle(.primary)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("passage.shortcut.\(place.id)")
    }

    private func search() async {
        let text = query
        searching = true
        defer { if text == query { searching = false } }
        // Wait for a pause in typing. A newer query cancels this one.
        guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
        let isReference = VerseParser.shared.parseReference(text) != nil
        let edition = self.edition
        let results = await Task.detached(priority: .userInitiated) {
            isReference ? nil : ScriptureDatabase.shared?.search(text, edition: edition)
        }.value
        guard !Task.isCancelled else { return }
        found = results ?? ScriptureDatabase.SearchResults(verses: [], total: 0)
    }

    private func open(_ place: ReadingPlace) {
        opening = true
        Task {
            if await onSelect(place) { dismiss() }
            else { error = "Check this reference and your connection, then try again." }
            opening = false
        }
    }
}
