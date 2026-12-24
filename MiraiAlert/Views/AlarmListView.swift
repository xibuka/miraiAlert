import SwiftUI

struct AlarmListView: View {
    @EnvironmentObject private var service: AlarmService
    @State private var clearing = false

    private var history: [AlarmModel] { service.alarms.filter { service.statuses[$0.id] == .expired } }

    var body: some View {
        NavigationStack {
            List {
                if service.permission == .denied || service.permission == .notDetermined {
                    Section {
                        PermissionButton()
                    } footer: {
                        Text("You can keep alarms off and enable them later.")
                    }
                }
                if service.alarms.isEmpty {
                    ContentUnavailableView("No Alarms", systemImage: "alarm",
                                           description: Text("Add an alarm to get started"))
                        .listRowBackground(Color.clear)
                }
                let scheduled = service.alarms.filter { service.statuses[$0.id]?.scheduled == true }
                let next = service.upcoming.first
                if let next { rows("Next alarm", [next], featured: true) }
                rows("Upcoming", scheduled.filter { $0.id != next?.id })
                rows("Needs attention", service.alarms.filter {
                    [.failed, .pending, .confirm, .checking].contains(service.statuses[$0.id] ?? .checking)
                })
                rows("Disabled", service.alarms.filter { service.statuses[$0.id] == .disabled })
                rows("History", history.reversed())
                if !history.isEmpty {
                    Button("Clear history", role: .destructive) { clearing = true }
                        .confirmationDialog("Delete expired alarms?", isPresented: $clearing) {
                            Button("Clear history", role: .destructive) { remove(history) }
                        }
                }
            }
            .accessibilityIdentifier("alarms_list")
            .navigationTitle("Alarms")
            .refreshable { await service.refresh() }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Menu {
                        if let support = URL(string: "https://github.com/xibuka/miraiAlert/blob/main/SUPPORT.md") {
                            Link("Help and Support", destination: support)
                        }
                        if let policy = URL(string: "https://github.com/xibuka/miraiAlert/blob/main/PRIVACY.md") {
                            Link("Privacy Policy", destination: policy)
                        }
                    } label: { Label("Settings", systemImage: "gearshape") }
                    if !service.alarms.isEmpty { EditButton() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { service.selected = AlarmModel(date: AlarmModel.initialDate()) }
                        label: { Label("Add Alarm", systemImage: "plus") }
                        .accessibilityIdentifier("add_alarm_button")
                }
            }
        }
    }

    @ViewBuilder
    private func rows(_ title: LocalizedStringKey, _ models: [AlarmModel], featured: Bool = false) -> some View {
        if !models.isEmpty {
            Section(title) {
                ForEach(models) { alarm in
                    AlarmRowView(alarm: alarm, status: service.statuses[alarm.id] ?? .checking, featured: featured)
                        .listRowBackground(featured ? Color.orange.opacity(0.13) : Color(uiColor: .secondarySystemGroupedBackground))
                        .contextMenu {
                            if let status = service.statuses[alarm.id], status != .expired {
                                Button {
                                    Task { await service.toggle(alarm, on: !status.scheduled) }
                                } label: {
                                    if status.scheduled { Label("Disable alarm", systemImage: "bell.slash") }
                                    else { Label("Enable alarm", systemImage: "bell") }
                                }
                            }
                            Button("Duplicate", systemImage: "plus.square.on.square") { service.selected = alarm.copy() }
                            Button("Delete Alarm", systemImage: "trash", role: .destructive) { remove([alarm]) }
                        }
                        .swipeActions(edge: .leading) {
                            Button("Duplicate", systemImage: "plus.square.on.square") { service.selected = alarm.copy() }
                                .tint(.orange)
                        }
                }
                .onDelete { offsets in remove(offsets.map { models[$0] }) }
            }
        }
    }

    private func remove(_ models: [AlarmModel]) {
        Task {
            do { try await service.delete(Set(models.map(\.id))) }
            catch { service.message = error.localizedDescription }
        }
    }
}

struct PermissionButton: View {
    @EnvironmentObject private var service: AlarmService
    @Environment(\.openURL) private var openURL

    var body: some View {
        if service.permission == .notDetermined {
            Button("Allow alerts", systemImage: "bell.badge") { Task { await service.authorize() } }
        } else if service.permission == .denied {
            Button("Enable alerts in Settings", systemImage: "gear") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }
    }
}
