import AlarmKit
import CoreData
import WidgetKit
import SwiftUI
import OSLog

@MainActor
final class AlarmService: ObservableObject {
    static let shared: AlarmService = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting") || NSClassFromString("XCTestCase") != nil {
            return AlarmService(store: .init(inMemory: true), scheduler: PreviewScheduler())
        }
        #endif
        let store = PersistenceController(cloud: UserDefaults.standard.bool(forKey: "cloudEnabled"))
        let scheduler: any AlarmScheduler
        if #available(iOS 26, *) { scheduler = AlarmKitScheduler() }
        else { scheduler = NotificationScheduler() }
        return AlarmService(store: store, scheduler: scheduler, publishWidget: true)
    }()

    @Published private(set) var alarms: [AlarmModel] = []
    @Published private(set) var statuses: [UUID: AlarmStatus] = [:]
    @Published private(set) var permission: Permission = .unknown
    @Published var message: String?
    @Published var selected: AlarmModel?
    @Published var ringing: AlarmModel?
    let store: PersistenceController
    let scheduler: any AlarmScheduler
    private var context: NSManagedObjectContext { store.container.viewContext }
    private let publishWidget: Bool
    private var verified: [UUID: AlarmModel] = [:]
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var pendingRings: [AlarmModel] = []

    init(store: PersistenceController, scheduler: any AlarmScheduler, publishWidget: Bool = false) {
        self.store = store
        self.scheduler = scheduler
        self.publishWidget = publishWidget
    }

    // MainActor is reentrant across system calls. Serialize complete mutations and refreshes.
    private func acquire() async {
        if busy { await withCheckedContinuation { waiters.append($0) } }
        busy = true
    }

    private func release() {
        if waiters.isEmpty { busy = false }
        else { waiters.removeFirst().resume() }
    }

    private func records() throws -> [AlarmEntity] {
        guard store.loadError == nil else { throw AlarmError.storage }
        let request = NSFetchRequest<AlarmEntity>(entityName: "AlarmEntity")
        request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: true)]
        return try context.fetch(request)
    }

    func authorize() async {
        do { try await scheduler.authorize() }
        catch { message = AlarmError.permission.localizedDescription }
        await refresh()
    }

    func refresh() async {
        await acquire()
        defer { release() }
        await reconcile()
    }

    func toggle(_ alarm: AlarmModel, on: Bool) async {
        if on && permission == .notDetermined { await authorize() }
        guard var value = alarms.first(where: { $0.id == alarm.id }) else { return }
        value.isEnabled = on
        do { try await save(value, editing: true) }
        catch { message = error.localizedDescription }
    }

    func save(_ value: AlarmModel, editing: Bool = false) async throws {
        await acquire()
        defer { release() }
        guard value.date > Date() || (editing && !value.isEnabled) else { throw AlarmError.expired }
        let existing = try records().first { $0.id == value.id }
        guard (existing != nil) == editing else { throw AlarmError.invalidData }
        var model = value
        model.confirmed = true
        model.note = model.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if model.isEnabled {
            permission = await scheduler.permission()
            guard permission == .allowed else { throw AlarmError.permission }
            do {
                try await scheduler.schedule(model)
                verified[model.id] = model
            } catch {
                verified[model.id] = nil
                await reconcile()
                throw AlarmError.schedule
            }
        }
        let entity = try existing ?? AlarmEntity.insert(in: context)
        entity.apply(model)
        try await commit()
        if model.isEnabled && statuses[model.id]?.scheduled != true { throw AlarmError.schedule }
    }

    func delete(_ ids: Set<UUID>) async throws {
        await acquire()
        defer { release() }
        for entity in try records() where entity.id.map(ids.contains) == true { context.delete(entity) }
        try await commit()
    }

    private func commit() async throws {
        do { try context.save() }
        catch {
            context.rollback()
            await reconcile()
            throw AlarmError.storage
        }
        await reconcile()
    }

    private func reconcile() async {
        permission = await scheduler.permission()
        do {
            let entities = try records()
            let models = entities.compactMap(\.model)
            guard models.count == entities.count, Set(models.map(\.id)).count == models.count else {
                throw AlarmError.invalidData
            }
            alarms = models
            let inventory = try await scheduler.inventory()
            var states = [UUID: AlarmStatus]()
            var failed = false
            let ids = Set(models.map(\.id))
            for orphan in inventory.all.subtracting(ids) {
                do { try scheduler.cancel(orphan) } catch { failed = true }
            }
            verified = verified.filter { ids.contains($0.key) }
            for (entity, var alarm) in zip(entities, models) {
                let id = alarm.id
                do {
                    if alarm.isEnabled, inventory.active.contains(id) {
                        states[id] = .active
                    } else if alarm.date <= .now || !alarm.isEnabled {
                        states[id] = alarm.date <= .now ? .expired : .disabled
                        if inventory.all.contains(id) { try scheduler.cancel(id) }
                        verified[id] = nil
                    } else if !alarm.confirmed && !inventory.all.contains(id) {
                        // Old versions saved "without notifications" with isEnabled = true.
                        states[id] = .confirm
                    } else {
                        if !alarm.confirmed {
                            alarm.confirmed = true
                            entity.confirmed = true
                        }
                        if permission != .allowed {
                            states[id] = inventory.legacy.contains(id) && inventory.legacyAllowed ? .legacy : .pending
                        } else {
                            if verified[id] != alarm || !inventory.scheduled.contains(id) || inventory.legacy.contains(id) {
                                try await scheduler.schedule(alarm)
                                verified[id] = alarm
                            }
                            states[id] = .scheduled
                        }
                    }
                } catch {
                    states[id] = .failed
                    failed = true
                }
            }
            // A successful API call alone does not confirm the request is still pending.
            let final = try await scheduler.inventory()
            for alarm in models where states[alarm.id] == .scheduled {
                if final.active.contains(alarm.id) {
                    states[alarm.id] = .active
                } else if alarm.date <= .now {
                    states[alarm.id] = .expired
                } else if !final.scheduled.contains(alarm.id) {
                    states[alarm.id] = .failed
                    failed = true
                }
            }
            if context.hasChanges { try context.save() }
            alarms = entities.compactMap(\.model)
            statuses = states
            if failed { message = AlarmError.schedule.localizedDescription }
        } catch {
            context.rollback()
            statuses = Dictionary(uniqueKeysWithValues: alarms.map { ($0.id, .failed) })
            message = (error as? AlarmError ?? .schedule).localizedDescription
            Logger().error("Alarm refresh failed: \(error.localizedDescription)")
        }
        updateWidget()
    }

    var upcoming: [AlarmModel] {
        alarms.filter { statuses[$0.id]?.scheduled == true && $0.date > .now }
    }

    private func updateWidget() {
        guard publishWidget, let defaults = AlarmSnapshot.store(),
              let data = try? JSONEncoder().encode(upcoming.map { AlarmSnapshot(id: $0.id, date: $0.date) }),
              defaults.data(forKey: AlarmSnapshot.key) != data else { return }
        defaults.set(data, forKey: AlarmSnapshot.key)
        WidgetCenter.shared.reloadTimelines(ofKind: "MiraiNextAlarm")
    }

    func open(_ id: UUID) async {
        await refresh()
        selected = alarms.first { $0.id == id }
    }

    func receive(_ id: UUID, snooze: Bool) async {
        await refresh()
        guard let alarm = alarms.first(where: { $0.id == id && $0.isEnabled }) else { return }
        if snooze {
            await postpone(alarm)
        } else if ringing == nil {
            ringing = alarm
            AlarmSoundPlayer.shared.play(alarm.sound, repeating: true)
        } else if ringing?.id != id {
            pendingRings.append(alarm)
        }
    }

    func postpone(_ alarm: AlarmModel) async {
        var next = alarm
        next.date = Date().addingTimeInterval(300)
        do { try await save(next, editing: true) }
        catch { message = error.localizedDescription }
    }

    func stop(snooze: Bool) async {
        guard let current = ringing else { return }
        AlarmSoundPlayer.shared.stop()
        ringing = pendingRings.isEmpty ? nil : pendingRings.removeFirst()
        if let ringing { AlarmSoundPlayer.shared.play(ringing.sound, repeating: true) }
        if snooze { await postpone(current) }
    }
}

#if DEBUG
@MainActor
final class PreviewScheduler: AlarmScheduler {
    var access: Permission = ProcessInfo.processInfo.arguments.contains("--denied") ? .denied : .allowed
    var scheduled = [UUID: AlarmModel]()
    var active = Set<UUID>()
    var failNext = false
    func permission() async -> Permission { access }
    func authorize() async throws { access = .allowed }
    func inventory() async throws -> ScheduleInventory { .init(scheduled: Set(scheduled.keys), active: active) }
    func schedule(_ alarm: AlarmModel) async throws {
        if failNext { failNext = false; throw AlarmError.schedule }
        scheduled[alarm.id] = alarm
    }
    func cancel(_ id: UUID) { scheduled[id] = nil; active.remove(id) }
}
#endif
