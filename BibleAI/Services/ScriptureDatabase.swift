import Foundation
import SQLite3

/// The complete Bible, original-language words and cross-references, bundled with the app.
/// Built by scripts/build-scripture-db.py from openly licensed sources. Read-only and offline.
final class ScriptureDatabase: @unchecked Sendable {
    static let shared = Bundle.main.url(forResource: "Scripture", withExtension: "db").flatMap(ScriptureDatabase.init(url:))

    struct Word: Identifiable, Hashable {
        /// Strong's number, such as G26 or H2617.
        let id: String
        let lemma: String
        let transliteration: String
        let pronunciation: String
        let meaning: String
        let usage: String
    }

    struct CrossReference: Identifiable, Hashable {
        let start: ReadingPlace
        let end: ReadingPlace?
        var id: String { "\(start.id)-\(end?.id ?? "")" }
        var label: String {
            let first = "\(start.book) \(start.chapter):\(start.verse)"
            guard let end else { return first }
            if end.book != start.book { return "\(first) – \(end.book) \(end.chapter):\(end.verse)" }
            if end.chapter != start.chapter { return "\(first)–\(end.chapter):\(end.verse)" }
            return "\(first)–\(end.verse)"
        }
    }

    struct SearchResults {
        let verses: [BibleVerse]
        let total: Int
    }

    private let handle: OpaquePointer
    private let lock = NSLock()

    init?(url: URL) {
        var opened: OpaquePointer?
        guard sqlite3_open_v2(url.path, &opened, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let opened else {
            sqlite3_close(opened)
            return nil
        }
        handle = opened
    }

    deinit { sqlite3_close(handle) }

    // MARK: Reading

    func chapter(book: String, number: Int, edition: ReaderEdition) -> [BibleVerse] {
        guard let first = Self.key(ReadingPlace(book: book, chapter: number, verse: 0)) else { return [] }
        return rows("SELECT id, \(edition.column) FROM verses WHERE id BETWEEN ? AND ? AND \(edition.column) IS NOT NULL ORDER BY id",
                    [.number(first), .number(first + 999)]) { verse($0, edition) }.compactMap { $0 }
    }

    func verse(at place: ReadingPlace, edition: ReaderEdition) -> BibleVerse? {
        guard let id = Self.key(place) else { return nil }
        return rows("SELECT id, \(edition.column) FROM verses WHERE id = ? AND \(edition.column) IS NOT NULL",
                    [.number(id)]) { verse($0, edition) }.first ?? nil
    }

    // MARK: Search

    /// Verses containing every typed word, matched from the start of a word. Exact phrases come first.
    func search(_ text: String, edition: ReaderEdition, limit: Int = 100) -> SearchResults {
        let phrase = Self.searchable(text)
        let terms = phrase.split(separator: " ").map(String.init)
        guard phrase.count >= 3, !terms.isEmpty else { return SearchResults(verses: [], total: 0) }
        // LIKE narrows the rows; the word-boundary check below decides.
        let filter = terms.map { _ in "\(edition.column) LIKE ?" }.joined(separator: " AND ")
        let found = rows("SELECT id, \(edition.column) FROM verses WHERE \(filter) ORDER BY id",
                         terms.map { .text("%\($0)%") }) { verse($0, edition) }.compactMap { $0 }
        var exact: [BibleVerse] = [], others: [BibleVerse] = []
        for verse in found {
            let padded = " " + Self.searchable(verse.text)
            guard terms.allSatisfy({ padded.contains(" " + $0) }) else { continue }
            if padded.contains(" " + phrase) { exact.append(verse) } else { others.append(verse) }
        }
        return SearchResults(verses: Array((exact + others).prefix(limit)), total: exact.count + others.count)
    }

    /// Lowercase words separated by single spaces, keeping apostrophes the way the text prints them.
    static func searchable(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "'", with: "\u{2019}")
            .split { !($0.isLetter || $0.isNumber || $0 == "\u{2019}") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\u{2019}")) }
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: Study sources

    /// Dictionary entries for the Hebrew or Greek words behind a verse, in the order they appear.
    func words(at place: ReadingPlace) -> [Word] {
        guard let id = Self.key(place),
              let list = rows("SELECT words FROM verses WHERE id = ?", [.number(id)], { text($0, 0) }).first else { return [] }
        return list.split(separator: " ").compactMap { number in
            rows("SELECT id, lemma, translit, pron, meaning, usage FROM lexicon WHERE id = ?", [.text(String(number))]) {
                Word(id: text($0, 0), lemma: text($0, 1), transliteration: text($0, 2),
                     pronunciation: text($0, 3), meaning: text($0, 4), usage: text($0, 5))
            }.first
        }
    }

    func crossReferences(for place: ReadingPlace) -> [CrossReference] {
        guard let id = Self.key(place),
              let list = rows("SELECT refs FROM verses WHERE id = ?", [.number(id)], { text($0, 0) }).first else { return [] }
        return list.split(separator: ",").compactMap { item in
            let ends = item.split(separator: "-").compactMap { Int($0) }
            guard let first = ends.first, let start = Self.place(first) else { return nil }
            return CrossReference(start: start, end: ends.count > 1 ? Self.place(ends[1]) : nil)
        }
    }

    // MARK: Keys

    static func key(_ place: ReadingPlace) -> Int? {
        guard let index = BibleBookInfo.allBooks.firstIndex(where: { $0.name == place.book }),
              (1...BibleBookInfo.allBooks[index].chapterCount).contains(place.chapter),
              (0...999).contains(place.verse) else { return nil }
        return (index + 1) * 1_000_000 + place.chapter * 1_000 + place.verse
    }

    static func place(_ key: Int) -> ReadingPlace? {
        let index = key / 1_000_000 - 1
        guard BibleBookInfo.allBooks.indices.contains(index) else { return nil }
        return ReadingPlace(book: BibleBookInfo.allBooks[index].name, chapter: key / 1_000 % 1_000, verse: key % 1_000)
    }

    // MARK: SQLite

    private enum Value { case number(Int), text(String) }

    private func verse(_ row: OpaquePointer, _ edition: ReaderEdition) -> BibleVerse? {
        guard let place = Self.place(Int(sqlite3_column_int64(row, 0))) else { return nil }
        return BibleVerse(book: place.book, chapter: place.chapter, verse: place.verse,
                          text: text(row, 1), translation: edition.rawValue)
    }

    private func text(_ row: OpaquePointer, _ column: Int32) -> String {
        sqlite3_column_text(row, column).map { String(cString: $0) } ?? ""
    }

    private func rows<T>(_ sql: String, _ values: [Value], _ read: (OpaquePointer) -> T) -> [T] {
        lock.lock()
        defer { lock.unlock() }
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &prepared, nil) == SQLITE_OK, let statement = prepared else { return [] }
        defer { sqlite3_finalize(statement) }
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            switch value {
            case .number(let number): sqlite3_bind_int64(statement, Int32(offset + 1), Int64(number))
            case .text(let string): sqlite3_bind_text(statement, Int32(offset + 1), string, -1, copy)
            }
        }
        var result: [T] = []
        while sqlite3_step(statement) == SQLITE_ROW { result.append(read(statement)) }
        return result
    }
}

private extension ReaderEdition {
    var column: String {
        switch self {
        case .kjv: return "kjv"
        case .web: return "web"
        case .bsb: return "bsb"
        }
    }
}
