import Foundation
import UserNotifications

/// The daily "time to read" notification chosen in onboarding (and changeable in Settings).
enum DailyReminder: String, CaseIterable, Identifiable {
    case off, morning, midday, evening
    var id: String { rawValue }
    static let key = "dailyReminder.slot"
    private static let identifier = "bibleai.daily-reading"

    var title: String {
        switch self {
        case .off: return "Off"
        case .morning: return "Morning"
        case .midday: return "Midday"
        case .evening: return "Evening"
        }
    }
    var detail: String {
        switch self {
        case .off: return "No daily reminder"
        case .morning: return "8:00 AM, start the day in the Word"
        case .midday: return "12:30 PM, a pause in the middle of the day"
        case .evening: return "8:00 PM, end the day with Scripture"
        }
    }
    var time: (hour: Int, minute: Int)? {
        switch self {
        case .off: return nil
        case .morning: return (8, 0)
        case .midday: return (12, 30)
        case .evening: return (20, 0)
        }
    }

    static var current: DailyReminder {
        DailyReminder(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .off
    }

    /// Days of reminders kept ready. Each opening of the app refills them, and iOS holds at most 64.
    static let daysAhead = 30

    /// Saves the choice and (re)schedules the notifications. Asks for permission if needed.
    static func set(_ slot: DailyReminder) async {
        UserDefaults.standard.set(slot.rawValue, forKey: key)
        let center = UNUserNotificationCenter.current()
        guard slot.time != nil else { return await schedule(slot) }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return }
        await schedule(slot)
    }

    /// Tops up the coming days without ever asking for permission.
    static func refresh() async {
        guard current != .off else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        await schedule(current)
    }

    /// Each reminder carries that day's actual verse, the same one Discover opens with.
    private static func schedule(_ slot: DailyReminder) async {
        let center = UNUserNotificationCenter.current()
        // The bare identifier is the repeating reminder from earlier versions.
        center.removePendingNotificationRequests(withIdentifiers: [identifier] + (0..<daysAhead).map { "\(identifier).\($0)" })
        guard let time = slot.time else { return }
        for (index, day) in upcoming(hour: time.hour, minute: time.minute).enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "Time for today's reading"
            content.body = "A few minutes in the Word."
            if let verse = ScriptureDatabase.shared?.verse(at: DiscoverFeed.verseOfTheDay(on: day), edition: .preferred()) {
                content.title = verse.fullReference
                content.body = verse.text
            }
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: day)
            try? await center.add(UNNotificationRequest(identifier: "\(identifier).\(index)", content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// The next reminder times, starting today if today's hasn't passed.
    static func upcoming(hour: Int, minute: Int, after now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0...daysAhead).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today)
                .flatMap { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: $0) }
        }.filter { $0 > now }.prefix(daysAhead).map { $0 }
    }
}
