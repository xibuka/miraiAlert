import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var service: AlarmService
    var body: some View {
        AlarmListView()
            .sheet(item: $service.selected) { draft in
                AlarmEditorView(draft: draft, editing: service.alarms.contains { $0.id == draft.id })
                    .overlay { if let alarm = service.ringing { ForegroundAlarmView(alarm: alarm) } }
                    .interactiveDismissDisabled(service.ringing != nil)
            }
            .overlay { if let alarm = service.ringing { ForegroundAlarmView(alarm: alarm) } }
            .alert("Alarm issue", isPresented: Binding(get: { service.message != nil && service.selected == nil },
                                                        set: { if !$0 { service.message = nil } })) {
                Button("Retry") { Task { await service.refresh() } }
                Button("OK", role: .cancel) {}
            } message: { Text(service.message ?? "") }
    }
}
