import Foundation

/// Verses to browse out of order, grouped by what a reader may be looking for.
/// This file holds references only. The words always come from the bundled Bible text.
enum DiscoverTopic: String, CaseIterable, Identifiable {
    case forYou = "For You"
    case peace = "Peace"
    case anxiety = "Anxiety"
    case strength = "Strength"
    case hope = "Hope"
    case love = "Love"
    case forgiveness = "Forgiveness"
    case grief = "Grief"
    case guidance = "Guidance"
    case gratitude = "Gratitude"
    case faith = "Faith"
    case prayer = "Prayer"
    case wisdom = "Wisdom"

    var id: String { rawValue }

    var places: [ReadingPlace] {
        self == .forYou ? Self.everything : Self.catalog[self] ?? []
    }

    private static let everything: [ReadingPlace] = {
        var seen = Set<String>()
        return allCases.flatMap { catalog[$0] ?? [] }.filter { seen.insert($0.id).inserted }
    }()

    private static let catalog: [DiscoverTopic: [ReadingPlace]] = references.mapValues { list in
        list.split(separator: ";").compactMap { place(String($0).trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    /// "1 John 4:18" to a place in this Bible. A mistyped reference is dropped here and fails the reading checks.
    static func place(_ reference: String) -> ReadingPlace? {
        guard let space = reference.lastIndex(of: " ") else { return nil }
        let numbers = reference[reference.index(after: space)...].split(separator: ":").compactMap { Int($0) }
        let book = String(reference[..<space])
        guard numbers.count == 2, let info = BibleBookInfo.allBooks.first(where: { $0.name == book }),
              (1...info.chapterCount).contains(numbers[0]) else { return nil }
        return ReadingPlace(book: book, chapter: numbers[0], verse: numbers[1])
    }

    static let references: [DiscoverTopic: String] = [
        .peace: """
            John 14:27; John 16:33; Philippians 4:7; Isaiah 26:3; Psalms 4:8; Psalms 29:11; Psalms 46:10; Psalms 23:2; \
            Colossians 3:15; Matthew 11:28; Matthew 11:29; Romans 5:1; Numbers 6:24; Isaiah 32:17; 2 Thessalonians 3:16; \
            Mark 4:39; Psalms 62:1; Isaiah 54:10
            """,
        .anxiety: """
            Philippians 4:6; 1 Peter 5:7; Matthew 6:34; Matthew 6:26; Matthew 6:27; Isaiah 41:10; Psalms 94:19; Psalms 55:22; \
            Psalms 56:3; Psalms 34:4; Luke 12:25; Deuteronomy 31:8; Joshua 1:9; 2 Timothy 1:7; Isaiah 43:1; Psalms 27:1; \
            Proverbs 12:25; John 14:1
            """,
        .strength: """
            Philippians 4:13; Isaiah 40:29; Isaiah 40:31; 2 Corinthians 12:9; Psalms 46:1; Psalms 73:26; Ephesians 6:10; \
            Exodus 15:2; Nehemiah 8:10; Psalms 28:7; Psalms 18:2; Habakkuk 3:19; Psalms 121:2; Deuteronomy 31:6; \
            1 Corinthians 16:13; 2 Corinthians 4:8; Galatians 6:9; James 1:12
            """,
        .hope: """
            Jeremiah 29:11; Romans 15:13; Romans 8:28; Romans 8:18; Lamentations 3:22; Lamentations 3:23; Hebrews 6:19; \
            Romans 5:3; Romans 12:12; Psalms 42:11; Psalms 130:5; Isaiah 43:19; 1 Peter 1:3; 2 Corinthians 4:17; \
            Micah 7:7; Psalms 27:13; Titus 2:13; Revelation 21:5
            """,
        .love: """
            John 3:16; 1 John 4:19; 1 John 4:18; 1 John 4:7; 1 John 4:8; 1 Corinthians 13:4; 1 Corinthians 13:13; Romans 5:8; \
            Romans 8:39; John 13:34; John 15:13; Zephaniah 3:17; Psalms 136:1; Ephesians 3:18; Ephesians 4:2; Colossians 3:14; \
            1 Peter 4:8; Matthew 22:37; Matthew 22:39; 1 John 3:18; Song of Solomon 8:7
            """,
        .forgiveness: """
            1 John 1:9; Ephesians 4:32; Colossians 3:13; Psalms 103:12; Psalms 32:5; Psalms 51:10; Isaiah 1:18; Isaiah 43:25; \
            Micah 7:19; Matthew 6:14; Luke 6:37; Romans 8:1; 2 Corinthians 5:17; Acts 3:19; Luke 15:20; Psalms 86:5; \
            Ephesians 1:7; Luke 23:34
            """,
        .grief: """
            Psalms 34:18; Matthew 5:4; Psalms 147:3; Revelation 21:4; John 11:35; John 11:25; Psalms 23:4; 2 Corinthians 1:3; \
            2 Corinthians 1:4; Psalms 30:5; Isaiah 53:4; 1 Thessalonians 4:13; Psalms 116:15; Isaiah 61:3; Psalms 73:23; \
            Psalms 56:8; John 14:3; Ecclesiastes 3:4
            """,
        .guidance: """
            Proverbs 3:5; Proverbs 3:6; Psalms 32:8; Psalms 119:105; James 1:5; Isaiah 30:21; Psalms 25:4; Psalms 37:23; \
            Proverbs 16:9; Proverbs 16:3; John 16:13; Psalms 143:8; Isaiah 58:11; Micah 6:8; Psalms 37:5; Romans 12:2; \
            John 8:12; Proverbs 11:14
            """,
        .gratitude: """
            1 Thessalonians 5:18; Psalms 118:24; Psalms 107:1; Psalms 100:4; Psalms 103:2; Colossians 3:17; Psalms 9:1; \
            James 1:17; Psalms 136:26; Philippians 4:4; Psalms 95:2; 2 Corinthians 9:15; Psalms 16:11; Psalms 126:3; \
            Ephesians 5:20; Psalms 34:1; Psalms 150:6; Psalms 92:1
            """,
        .faith: """
            Hebrews 11:1; Hebrews 11:6; 2 Corinthians 5:7; Ephesians 2:8; Romans 10:17; Mark 9:24; Matthew 17:20; James 2:17; \
            Galatians 2:20; John 20:29; Romans 1:16; Hebrews 12:1; Hebrews 12:2; Mark 11:24; Romans 10:9; John 6:35; \
            2 Timothy 4:7; Proverbs 30:5
            """,
        .prayer: """
            Matthew 6:9; Matthew 7:7; 1 Thessalonians 5:17; Jeremiah 33:3; Jeremiah 29:12; Psalms 145:18; James 5:16; \
            1 John 5:14; Romans 8:26; Matthew 6:6; Psalms 5:3; Luke 11:9; Psalms 141:2; Matthew 18:20; 2 Chronicles 7:14; \
            Psalms 19:14; Colossians 4:2; Psalms 66:20
            """,
        .wisdom: """
            Proverbs 9:10; Proverbs 1:7; Proverbs 4:23; Proverbs 15:1; Proverbs 17:22; Proverbs 27:17; Proverbs 18:10; \
            Proverbs 2:6; Proverbs 31:25; Ecclesiastes 3:1; Ecclesiastes 4:9; Ecclesiastes 12:13; Matthew 7:12; Matthew 7:24; \
            James 1:19; James 3:17; Colossians 3:23; Psalms 90:12; Proverbs 19:21; Galatians 6:7
            """
    ]
}

enum DiscoverFeed {
    /// One verse for the day, the same in the feed and in the daily reminder.
    /// Every verse in the collection appears once before any repeats.
    static func verseOfTheDay(on date: Date = Date(), calendar: Calendar = .current) -> ReadingPlace {
        let places = DiscoverTopic.forYou.places
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let start = gregorian.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let day = gregorian.dateComponents([.day], from: start, to: gregorian.startOfDay(for: date)).day ?? 0
        let lap = Int((Double(day) / Double(places.count)).rounded(.down))
        return shuffled(places, seed: UInt64(bitPattern: Int64(lap)))[day - lap * places.count]
    }

    /// A fresh order each day. For You opens with the verse of the day.
    static func order(for topic: DiscoverTopic, on date: Date = Date(), calendar: Calendar = .current) -> [ReadingPlace] {
        let day = Int(calendar.startOfDay(for: date).timeIntervalSince1970 / 3_600)
        let places = shuffled(topic.places, seed: UInt64(bitPattern: Int64(day)))
        guard topic == .forYou else { return places }
        let today = verseOfTheDay(on: date, calendar: calendar)
        return [today] + places.filter { $0 != today }
    }

    private static func shuffled(_ places: [ReadingPlace], seed: UInt64) -> [ReadingPlace] {
        var generator = SplitMix(state: seed)
        return places.shuffled(using: &generator)
    }

    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
}
