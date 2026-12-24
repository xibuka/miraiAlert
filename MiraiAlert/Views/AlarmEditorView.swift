import SwiftUI

struct AlarmEditorView: View {
    @State var draft: AlarmModel
    let editing: Bool
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var service: AlarmService
    @State private var errorText: String?
    @State private var saving = false
    @State private var wantsPermission = false
    @State private var preview = AlarmSoundPlayer()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.date, format: .dateTime.hour().minute())
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text(draft.date, format: .dateTime.year().month(.wide).day().weekday(.wide))
                            .foregroundStyle(.secondary)
                    }
                    Toggle("Enable alarm", isOn: $draft.isEnabled).accessibilityIdentifier("editor_switch")
                    if service.permission != .allowed { PermissionButton() }
                }
                Section("Date") {
                    DatePicker("Time", selection: $draft.date, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("time_picker")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 128))], spacing: 8) {
                        ForEach(QuickDate.allCases, id: \.rawValue) { option in
                            Button {
                                if let date = option.date(from: .now, time: draft.date) { draft.date = date }
                                else { errorText = String(localized: "This time does not exist on that date.") }
                            } label: {
                                Text(LocalizedStringKey(option.rawValue))
                                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 30)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    DatePicker("Date", selection: $draft.date, displayedComponents: .date)
                        .datePickerStyle(.graphical).accessibilityIdentifier("date_picker")
                }
                Section("Note") {
                    TextField("Alarm note", text: $draft.note, axis: .vertical)
                        .lineLimit(1...4).accessibilityIdentifier("note_field")
                }
                Section("Sound") {
                    ForEach(AlarmSound.allCases) { sound in
                        Button {
                            draft.sound = sound
                            preview.play(sound)
                        } label: {
                            HStack {
                                Label(LocalizedStringKey(sound.rawValue), systemImage: "speaker.wave.2")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if sound == draft.sound { Image(systemName: "checkmark") }
                            }
                        }
                        .accessibilityIdentifier("sound_" + sound.rawValue)
                        .accessibilityAddTraits(sound == draft.sound ? .isSelected : [])
                    }
                }
            }
            .navigationTitle(editing ? Text("Edit Alarm") : Text("Add Alarm"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.accessibilityIdentifier("save_alarm")
                }
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving)
            .onDisappear { preview.stop() }
            .onChange(of: service.ringing) { _, _ in preview.stop() }
            .alert("Alerts unavailable", isPresented: $wantsPermission) {
                Button("Save without alerts") { draft.isEnabled = false; save() }
                PermissionButton()
                Button("Cancel", role: .cancel) {}
            } message: { Text("Saved alarms will stay off until you enable them.") }
            .alert("Alarm issue", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK") {}
            } message: { Text(errorText ?? "") }
        }
    }

    private func save() {
        guard !saving else { return }
        preview.stop()
        guard draft.date > .now || (editing && !draft.isEnabled) else { errorText = AlarmError.expired.localizedDescription; return }
        saving = true
        Task {
            defer { saving = false }
            do {
                try await service.save(draft, editing: editing)
                dismiss()
            } catch AlarmError.permission {
                wantsPermission = true
            } catch {
                errorText = error.localizedDescription
                if service.alarms.contains(where: { $0.id == draft.id }) && !editing { dismiss() }
            }
        }
    }
}
