import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("reader.useSerif") private var useSerif = true
    @AppStorage("reader.textSize") private var textSize = 28.0
    @State private var reminderTick = 0
    @State private var showIntroduction = false

    var body: some View {
        NavigationStack {
            List {
                Section("Reading") {
                    Toggle("Serif Type", isOn: $useSerif)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Text Size")
                        Slider(value: $textSize, in: 20...38, step: 2) {
                            Text("Text Size")
                        } minimumValueLabel: {
                            Image(systemName: "textformat.size.smaller")
                        } maximumValueLabel: {
                            Image(systemName: "textformat.size.larger")
                        }
                        .accessibilityIdentifier("settings.textSize")
                    }
                    LabeledContent("Translation", value: ReaderEdition.preferred().name)
                }
                Section("Daily Reading") {
                    Picker("Reminder", selection: Binding(
                        get: { DailyReminder.current },
                        set: { slot in Task { await DailyReminder.set(slot); reminderTick += 1 } })) {
                        ForEach(DailyReminder.allCases) { Text($0.title).tag($0) }
                    }
                    .id(reminderTick)
                    .accessibilityIdentifier("settings.dailyReminder")
                    LabeledContent("Reading Streak", value: StreakStore.shared.currentStreakDescription)
                }
                Section {
                    NavigationLink("Text and Sources") { ScriptureSourcesView() }
                        .accessibilityIdentifier("settings.sources")
                } footer: {
                    Text("The whole Bible is on this device in three translations. Reading and search work without a connection.")
                }
                Section("BibleAI") {
                    NavigationLink("Subscription") { SubscriptionView() }
                    Button("Show Introduction") { showIntroduction = true }
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                }
            }
            .listStyle(.plain)
            .navigationTitle("Reading Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fullScreenCover(isPresented: $showIntroduction) { OnboardingView(isPresented: $showIntroduction) }
        }
    }
}
