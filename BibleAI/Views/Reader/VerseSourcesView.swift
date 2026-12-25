import SwiftUI

/// Cross-references with the actual text of each passage. No AI, no connection needed.
struct CrossReferencesView: View {
    let verse: BibleVerse
    private struct Entry: Identifiable {
        let reference: ScriptureDatabase.CrossReference
        let text: String
        var id: String { reference.id }
    }
    @State private var entries: [Entry] = []

    var body: some View {
        List {
            Section {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.reference.label).font(.subheadline.weight(.semibold))
                        Text(entry.text).font(.system(.body, design: .serif)).lineSpacing(3)
                    }
                    .padding(.vertical, 4)
                    .textSelection(.enabled)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("source.reference")
                }
            } header: { Text(verse.fullReference) } footer: {
                Text("Passages readers most often connect with this verse, from OpenBible.info (CC BY). For a range, the first verse is shown.")
            }
        }
        .listStyle(.plain)
        .navigationTitle("Cross-References")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let edition = ReaderEdition(rawValue: verse.translation) ?? .kjv
            entries = (ScriptureDatabase.shared?.crossReferences(for: verse.place) ?? []).compactMap { reference in
                ScriptureDatabase.shared?.verse(at: reference.start, edition: edition).map { Entry(reference: reference, text: $0.text) }
            }
        }
    }
}

/// Strong's dictionary entries for the words behind a verse. The entries are quoted, never generated.
struct OriginalWordsView: View {
    let verse: BibleVerse
    @State private var words: [ScriptureDatabase.Word] = []

    var body: some View {
        List {
            Section {
                ForEach(words) { word in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(word.lemma).font(.title2)
                            Text(word.transliteration).font(.subheadline).italic().foregroundStyle(.secondary)
                            Spacer()
                            Text(word.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Text(word.meaning).font(.body)
                        if !word.usage.isEmpty {
                            Text("In the King James Version: \(word.usage)").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .textSelection(.enabled)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("source.word.\(word.id)")
                }
            } header: { Text(verse.reference) } footer: {
                Text("Each word appears once, in dictionary form, in the order it first occurs. Definitions are from Strong’s dictionaries (1890). A definition lists what a word can mean, not what it means here. Psalm titles are included with verse 1. Translations sometimes follow a different manuscript, so an English word may have no match.")
            }
        }
        .listStyle(.plain)
        .navigationTitle(words.first?.id.hasPrefix("G") == true ? "Greek Words" : "Hebrew Words")
        .navigationBarTitleDisplayMode(.inline)
        .task { words = ScriptureDatabase.shared?.words(at: verse.place) ?? [] }
    }
}

struct ScriptureSourcesView: View {
    var body: some View {
        List {
            Section("Bible text") {
                source("King James Version", "Public domain in the United States.")
                source("World English Bible", "Public domain. The name is a trademark of eBible.org.", "https://worldenglish.bible")
                source("Berean Standard Bible", "Dedicated to the public domain by its publishers in 2023.", "https://berean.bible")
            }
            Section("Study sources") {
                source("Open Scriptures Hebrew Bible", "Hebrew words and Strong’s Hebrew dictionary. CC BY 4.0. Arranged by verse for this app.", "https://hb.openscriptures.org")
                source("Byzantine Textform", "Greek New Testament words, edited by Maurice A. Robinson and William G. Pierpont. Public domain.", "https://byzantinetext.com")
                source("Strong’s Greek dictionary", "Prepared by Ulrik Sandborg-Petersen. CC0.", "https://github.com/morphgnt/strongs-dictionary-xml")
                source("OpenBible.info cross-references", "CC BY. The eight most supported passages for each verse.", "https://www.openbible.info/labs/cross-references/")
            }
        }
        .listStyle(.plain)
        .navigationTitle("Text and Sources")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ title: String, _ detail: String, _ link: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
            if let link, let url = URL(string: link) { Link(url.host ?? link, destination: url).font(.subheadline) }
        }
        .padding(.vertical, 4)
    }
}
