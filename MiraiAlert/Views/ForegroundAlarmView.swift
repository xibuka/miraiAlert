import SwiftUI

struct ForegroundAlarmView: View {
    let alarm: AlarmModel
    @EnvironmentObject private var service: AlarmService
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "alarm.waves.left.and.right.fill").font(.largeTitle).foregroundStyle(.orange)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
            }
            Text(alarm.note.isEmpty ? String(localized: "Alarm") : alarm.note)
                .font(.title2).multilineTextAlignment(.center).lineLimit(4)
            Spacer()
            Button("Snooze 5 min") { Task { await service.stop(snooze: true) } }
                .buttonStyle(.borderedProminent).foregroundStyle(.black)
            Button("Stop") { Task { await service.stop(snooze: false) } }.buttonStyle(.bordered)
        }
        .controlSize(.large).padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
    }
}
