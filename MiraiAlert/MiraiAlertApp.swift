import SwiftUI
import CoreData
import AlarmKit

@main
struct MiraiAlertApp: App {
    @StateObject private var service = AlarmService.shared
    @Environment(\.scenePhase) private var phase

    init() { NotificationDelegate.shared.install() }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(service)
                .preferredColorScheme(.dark)
                .tint(.orange)
                .task(id: phase) {
                    guard phase == .active else { return }
                    await service.refresh()
                    if #available(iOS 26, *), service.scheduler is AlarmKitScheduler {
                        for await _ in AlarmManager.shared.alarmUpdates {
                            if Task.isCancelled { return }
                            await service.refresh()
                        }
                    }
                }
                .task(id: service.alarms.first(where: { $0.date > .now })?.date) {
                    guard let date = service.alarms.first(where: { $0.date > .now })?.date else { return }
                    do { try await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow) + 0.5)) }
                    catch { return }
                    await service.refresh()
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange, object: service.store.container.persistentStoreCoordinator).receive(on: DispatchQueue.main)) { _ in
                    if service.store.usesCloud { Task { await service.refresh() } }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    Task { await service.refresh() }
                }
                .onOpenURL { url in
                    if url.scheme == "mirai-alert", url.host == "alarm", let id = UUID(uuidString: url.lastPathComponent) {
                        Task { await service.open(id) }
                    }
                }
        }
    }
}
