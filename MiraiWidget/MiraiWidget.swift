import SwiftUI
import WidgetKit
import AlarmKit
import ActivityKit

struct Entry: TimelineEntry {
    let date: Date
    let alarm: AlarmSnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, alarm: .init(id: UUID(), date: .now.addingTimeInterval(3600)))
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entries()[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: entries(), policy: .atEnd))
    }

    private func entries() -> [Entry] {
        let data = AlarmSnapshot.store()?.data(forKey: AlarmSnapshot.key) ?? Data()
        let now = Date()
        let alarms = ((try? JSONDecoder().decode([AlarmSnapshot].self, from: data)) ?? []).filter { $0.date > now }
        var result = [Entry(date: now, alarm: alarms.first)]
        for date in Set(alarms.map(\.date)).sorted() {
            result.append(Entry(date: date, alarm: alarms.first { $0.date > date }))
        }
        return result
    }
}

struct NextAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MiraiNextAlarm", provider: Provider()) { entry in
            VStack(alignment: .leading, spacing: 6) {
                Label("Next alarm", systemImage: "alarm.fill").font(.caption.bold()).foregroundStyle(.orange)
                if let alarm = entry.alarm {
                    Text(alarm.date, format: .dateTime.hour().minute())
                        .font(.system(.title, design: .rounded, weight: .bold)).minimumScaleFactor(0.6)
                    Text(alarm.date, format: .dateTime.month().day().weekday()).font(.caption)
                    Text(alarm.date, style: .relative).font(.caption).monospacedDigit().foregroundStyle(.orange)
                } else {
                    Text("No Alarms").font(.headline)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(.black, for: .widget)
            .widgetURL(entry.alarm?.url)
        }
        .configurationDisplayName("Next alarm")
        .description("See your next scheduled alarm.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@available(iOSApplicationExtension 26.0, *)
struct SnoozeActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<MiraiMetadata>.self) { context in
            HStack {
                Label("Snooze", systemImage: "zzz")
                Spacer()
                timer(context.state)
            }.padding().activityBackgroundTint(.black).foregroundStyle(.orange)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Snooze", systemImage: "zzz") }
                DynamicIslandExpandedRegion(.trailing) { timer(context.state) }
            } compactLeading: { Image(systemName: "alarm.fill").foregroundStyle(.orange) }
            compactTrailing: { timer(context.state).frame(width: 48) }
            minimal: { Image(systemName: "zzz") }
        }
    }

    @ViewBuilder private func timer(_ state: AlarmPresentationState) -> some View {
        if case .countdown(let countdown) = state.mode {
            Text(timerInterval: countdown.startDate...countdown.fireDate, countsDown: true)
                .monospacedDigit().multilineTextAlignment(.trailing)
        } else { Image(systemName: "alarm.fill") }
    }
}

@main
struct MiraiWidgets: WidgetBundle {
    var body: some Widget {
        NextAlarmWidget()
        if #available(iOSApplicationExtension 26, *) { SnoozeActivity() }
    }
}
