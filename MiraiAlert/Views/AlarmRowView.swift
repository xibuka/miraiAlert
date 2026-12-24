import SwiftUI

struct AlarmRowView: View {
    let alarm: AlarmModel
    let status: AlarmStatus
    let featured: Bool
    @EnvironmentObject private var service: AlarmService
    @Environment(\.editMode) private var editMode
    @State private var saving = false

    var body: some View {
        HStack {
            Button {
                var draft = alarm
                if status == .confirm { draft.isEnabled = false }
                service.selected = draft
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(alarm.date, format: .dateTime.hour().minute())
                        .font(.system(featured ? .largeTitle : .title, design: .rounded, weight: .semibold))
                        .minimumScaleFactor(0.75)
                    Text(alarm.date, format: .dateTime.year().month().day().weekday()).font(.subheadline)
                    if !alarm.note.isEmpty { Text(alarm.note).lineLimit(2).foregroundStyle(.secondary) }
                    if featured {
                        Label { Text(alarm.date, style: .timer).monospacedDigit() }
                            icon: { Image(systemName: "hourglass") }
                            .font(.headline).foregroundStyle(.orange).padding(.vertical, 3)
                    }
                    Text(LocalizedStringKey(status.rawValue)).font(.caption.bold())
                        .foregroundStyle(status == .failed ? Color.red : (status.scheduled ? .orange : .secondary))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(featured ? "next_alarm" : "alarm_" + alarm.id.uuidString)
            if editMode?.wrappedValue != .active {
                if status == .expired {
                    Button("Reuse") { service.selected = alarm.copy() }.buttonStyle(.bordered)
                } else {
                    Toggle("Enable alarm", isOn: Binding(get: { status.scheduled }, set: change))
                        .labelsHidden().disabled(saving || status == .checking)
                        .accessibilityIdentifier("alarm_switch")
                        .accessibilityValue(Text(LocalizedStringKey(status.rawValue)))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func change(_ on: Bool) {
        saving = true
        Task {
            defer { saving = false }
            await service.toggle(alarm, on: on)
        }
    }
}
