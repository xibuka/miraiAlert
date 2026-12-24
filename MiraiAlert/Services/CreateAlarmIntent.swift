import AppIntents

struct CreateAlarmIntent: AppIntent {
    static var title: LocalizedStringResource = "Create alarm"
    static var openAppWhenRun = true

    @Parameter(title: "Date and time") var date: Date
    @Parameter(title: "Note") var note: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let service = AlarmService.shared
        let alarm = AlarmModel(date: date, note: note ?? "")
        guard date > .now else { throw AlarmError.expired }
        await service.refresh()
        if service.permission != .allowed {
            service.selected = alarm
            return .result(dialog: "Allow alerts and save your alarm in Mirai Alert.")
        }
        try await service.save(alarm)
        return .result(dialog: "Alarm scheduled.")
    }
}

struct MiraiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CreateAlarmIntent(), phrases: ["Create an alarm in \(.applicationName)"],
                    shortTitle: "Create alarm", systemImageName: "alarm.fill")
    }
}
