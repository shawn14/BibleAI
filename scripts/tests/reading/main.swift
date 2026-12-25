import Foundation

@main
struct ReadingProof {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw Failure(message: message) }
        print("PASS", message)
    }

    /// The bundled Bible, with no provider involved: these run before any network request.
    @MainActor static func checkBundledBible(_ folder: URL, _ defaults: UserDefaults) async throws {
        guard CommandLine.arguments.count > 1,
              let bible = ScriptureDatabase(url: URL(fileURLWithPath: CommandLine.arguments[1])) else {
            throw Failure(message: "bundled Bible missing")
        }
        let store = ScriptureChapterStore(directory: folder.appendingPathComponent("unused"), bible: bible)
        var chapters = 0
        for edition in ReaderEdition.allCases {
            for book in BibleBookInfo.allBooks {
                for number in 1...book.chapterCount {
                    guard try await !store.chapter(book: book.name, number: number, edition: edition).isEmpty else {
                        throw Failure(message: "\(edition.rawValue) \(book.name) \(number) is empty")
                    }
                    chapters += 1
                }
            }
        }
        // Verses these translations leave out on purpose. Any other gap means text was lost.
        let omitted: [ReaderEdition: Set<String>] = [
            .web: ["Luke 17:36", "Acts 8:37", "Acts 15:34", "Acts 24:7", "Romans 16:25", "Romans 16:26", "Romans 16:27"],
            .bsb: ["Matthew 17:21", "Matthew 18:11", "Matthew 23:14", "Mark 7:16", "Mark 9:44", "Mark 9:46", "Mark 11:26",
                   "Mark 15:28", "Luke 17:36", "Luke 23:17", "John 5:4", "Acts 8:37", "Acts 15:34", "Acts 24:7",
                   "Acts 28:29", "Romans 16:24"]
        ]
        for edition in ReaderEdition.allCases where edition != .kjv {
            var missing: Set<String> = []
            for book in BibleBookInfo.allBooks {
                for number in 1...book.chapterCount {
                    let present = Set(try await store.chapter(book: book.name, number: number, edition: edition).map(\.verse))
                    for verse in try await store.chapter(book: book.name, number: number, edition: .kjv)
                    where !present.contains(verse.verse) { missing.insert("\(book.name) \(number):\(verse.verse)") }
                }
            }
            try check(missing == omitted[edition], "\(edition.rawValue) has every verse it should \(missing.symmetricDifference(omitted[edition] ?? []).sorted())")
        }
        func kjv(_ book: String, _ chapter: Int, _ verse: Int) -> String {
            bible.verse(at: ReadingPlace(book: book, chapter: chapter, verse: verse), edition: .kjv)?.text ?? ""
        }
        try check(kjv("Ezekiel", 17, 24).components(separatedBy: "brought down the high tree").count == 2
                  && kjv("1 Chronicles", 11, 2).components(separatedBy: "ruler over my people Israel").count == 2
                  && kjv("Genesis", 50, 23).contains("the son of Manasseh")
                  && kjv("Psalms", 7, 1).hasPrefix("O LORD my God"), "copying errors in the KJV source are corrected")
        try check(chapters == 1_189 * 3, "all 1,189 chapters open offline in all three translations")
        try check(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("unused").path),
                  "no chapter fell back to the provider")

        let john = ReadingPlace(book: "John", chapter: 3, verse: 16)
        let wording = ReaderEdition.allCases.map { bible.verse(at: john, edition: $0)?.text ?? "" }
        try check(wording[0].contains("only begotten Son") && wording[1].contains("one and only Son")
                  && wording[2].contains("everyone who believes in Him"), "each translation keeps its own wording")
        let words = bible.words(at: john)
        try check(words.contains { $0.id == "G25" && $0.lemma == "ἀγαπάω" && !$0.meaning.isEmpty },
                  "John 3:16 lists the Greek word for loved")
        try check(bible.words(at: .beginning).contains { $0.id == "H1254" }, "Genesis 1:1 lists the Hebrew word for created")
        let references = bible.crossReferences(for: john)
        try check(references.first?.label == "Romans 5:8" && references.contains { $0.label == "1 John 4:9–10" },
                  "cross-references name real passages and ranges")

        let phrase = bible.search("The LORD is my shepherd", edition: .kjv)
        try check(phrase.verses.first?.reference == "Psalms 23:1", "a phrase finds its verse")
        try check(bible.search("wept jesus", edition: .kjv).verses.contains { $0.reference == "John 11:35" }, "words match in any order")
        let art = bible.search("art", edition: .kjv, limit: 5_000)
        try check(art.total == art.verses.count && art.verses.allSatisfy {
            ScriptureDatabase.searchable($0.text).split(separator: " ").contains { $0.hasPrefix("art") }
        }, "search matches the start of words, not the middle")
        try check(bible.search("don't", edition: .web).total > 0, "a typed apostrophe matches the printed one")
        try check(bible.search("%_%", edition: .kjv).total == 0 && bible.search("zzyzx", edition: .kjv).total == 0,
                  "symbols and unknown words find nothing")

        for topic in DiscoverTopic.allCases where topic != .forYou {
            let listed = DiscoverTopic.references[topic]?.split(separator: ";").count ?? 0
            try check(listed > 0 && topic.places.count == listed && Set(topic.places).count == listed
                      && topic.places.allSatisfy { place in ReaderEdition.allCases.allSatisfy { bible.verse(at: place, edition: $0) != nil } },
                      "every \(topic.rawValue) reference opens in every translation")
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        let newYear = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!
        let count = DiscoverTopic.forYou.places.count
        let days = (0..<count).map {
            DiscoverFeed.verseOfTheDay(on: calendar.date(byAdding: .day, value: $0, to: newYear)!, calendar: calendar)
        }
        try check(Set(days).count == count, "the daily verse doesn't repeat until all \(count) have been shown")
        let feed = DiscoverFeed.order(for: .forYou, on: newYear, calendar: calendar)
        try check(feed.first == days[0] && Set(feed).count == count && feed.count == count,
                  "Discover opens with the daily verse and repeats nothing")
        try check(feed == DiscoverFeed.order(for: .forYou, on: newYear.addingTimeInterval(3_600), calendar: calendar),
                  "the order holds through the day")

        let evening = calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 21))!
        let times = DailyReminder.upcoming(hour: 8, minute: 0, after: evening, calendar: calendar)
        try check(times.count == DailyReminder.daysAhead && times.allSatisfy { calendar.component(.hour, from: $0) == 8 }
                  && calendar.component(.day, from: times[0]) == 8, "reminders keep 8:00 across the clock change and skip a passed time")

        let feedModel = ScriptureFeedModel(defaults: defaults, chapters: store)
        try check(await feedModel.open(ReadingPlace(book: "Matthew", chapter: 17, verse: 21)), "open a verse the BSB leaves out")
        await feedModel.switchEdition(.bsb)
        try check(feedModel.edition == .bsb && feedModel.current?.reference == "Matthew 17:20",
                  "switching translation lands on the verse before, not an error")
        defaults.removeObject(forKey: ReaderEdition.preferenceKey)
        defaults.removeObject(forKey: "scripture.readingPlace.v1")
    }

    @MainActor static func main() async throws {
        let session = "BibleAI-reading-proof-\(UUID())"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(session)
        let defaults = UserDefaults(suiteName: session)!
        defer {
            defaults.removePersistentDomain(forName: session)
            try? FileManager.default.removeItem(at: folder)
        }
        try await checkBundledBible(folder, defaults)
        let store = ScriptureChapterStore(directory: folder.appendingPathComponent("chapters"))
        let reader = ScriptureFeedModel(defaults: defaults, chapters: store)
        let john = ReadingPlace(book: "John", chapter: 3, verse: 16)
        let psalm = ReadingPlace(book: "Psalms", chapter: 23, verse: 1)
        try check(await reader.open(john), "open John 3:16 from the KJV provider")
        try check(reader.current?.text.contains("only begotten Son") == true, "KJV text matches the requested edition")
        await reader.switchEdition(.web)
        guard let web = reader.current else { throw Failure(message: "WEB verse missing") }
        try check(web.place == john && web.translation == "WEB" && web.text.contains("one and only Son"), "WEB switches the wording at the same verse")
        let reopened = ScriptureFeedModel(defaults: defaults, chapters: store)
        await reopened.start()
        try check(reopened.current?.text == web.text && reopened.edition == .web, "saved verse and translation survive model recreation")
        try check(await reopened.open(psalm, asSharedPassage: true, edition: .kjv), "received KJV passage opens")
        reopened.visibleID = "Psalms|23|2"
        await reopened.didScroll()
        let fresh = ScriptureFeedModel(defaults: defaults, chapters: store)
        await fresh.start()
        try check(fresh.current?.place == john && fresh.edition == .web, "closing on a shared verse preserves the personal place and edition")
        await reopened.returnToReading()
        try check(reopened.current?.text == web.text && !reopened.isReadingSharedPassage, "Return restores the original reading")
        let jude = try await store.chapter(book: "Jude", number: 1, edition: .web)
        try check(jude.count == 25 && jude.last?.verse == 25, "all 25 verses of a single-chapter book are readable")
        let file = folder.appendingPathComponent("library/studies.json")
        let library = StudyLibrary(file: file)
        let study = SavedStudy(verse: web, source: .guide, title: "Persistence check", body: "A saved study body")
        try library.save(study)
        try library.save(SavedStudy(verse: web, source: .guide, title: study.title, body: study.body))
        let restored = StudyLibrary(file: file)
        try check(restored.studies.count == 1 && restored.studies.first?.matches(study) == true, "exact content and edition reopen once from the atomic study file")
        try restored.remove(study.id)
        try check(StudyLibrary(file: file).studies.isEmpty, "removed study stays removed after reopening")
        let invalid = Data("invalid".utf8)
        try invalid.write(to: file)
        let corrupt = StudyLibrary(file: file)
        var refused = false
        do { try corrupt.save(study) } catch { refused = true }
        let retained = try Data(contentsOf: file)
        try check(refused && retained == invalid, "a damaged library is reported and cannot be overwritten")
    }
}
