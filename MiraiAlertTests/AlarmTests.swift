import XCTest
import CoreData
import UserNotifications
import AVFoundation
@testable import MiraiAlert

@MainActor
final class AlarmTests: XCTestCase {
    private func fixture() -> (AlarmService, PreviewScheduler) {
        let scheduler = PreviewScheduler()
        return (AlarmService(store: PersistenceController(inMemory: true), scheduler: scheduler), scheduler)
    }

    func testEditReplacesOnlyItsOwnRequestAndPreservesID() async throws {
        let (service, scheduler) = fixture()
        var alarm = AlarmModel(date: .now.addingTimeInterval(3600))
        try await service.save(alarm)
        alarm.note = "  Flight  "
        alarm.sound = .bell
        alarm.date.addTimeInterval(600)
        try await service.save(alarm, editing: true)
        XCTAssertEqual(scheduler.scheduled.keys.sorted { $0.uuidString < $1.uuidString }, [alarm.id])
        XCTAssertEqual(scheduler.scheduled[alarm.id]?.note, "Flight")
        XCTAssertEqual(service.alarms.first?.sound, .bell)
        XCTAssertEqual(service.alarms.first?.date, alarm.date)
        alarm.isEnabled = false
        try await service.save(alarm, editing: true)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertEqual(service.statuses[alarm.id], .disabled)
        alarm.isEnabled = true
        try await service.save(alarm, editing: true)
        try await service.delete([alarm.id])
        XCTAssertTrue(service.alarms.isEmpty)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
    }

    func testDisabledSaveAndEditStayOffAfterGrant() async throws {
        let (service, scheduler) = fixture()
        scheduler.access = .denied
        var alarm = AlarmModel(date: .now.addingTimeInterval(3600))
        do { try await service.save(alarm); XCTFail("Expected denial") } catch AlarmError.permission {}
        alarm.isEnabled = false
        try await service.save(alarm)
        alarm.note = "Later"
        try await service.save(alarm, editing: true)
        await service.authorize()
        XCTAssertEqual(service.statuses[alarm.id], .disabled)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
    }

    func testReconcileRepairsMissingAndRemovesOrphans() async throws {
        let (service, scheduler) = fixture()
        let alarm = AlarmModel(date: .now.addingTimeInterval(3600))
        try await service.save(alarm)
        scheduler.scheduled = [UUID(): alarm]
        scheduler.access = .denied
        await service.refresh()
        XCTAssertEqual(service.statuses[alarm.id], .pending)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        await service.authorize()
        XCTAssertEqual(scheduler.scheduled[alarm.id], alarm)
        XCTAssertEqual(service.upcoming.map(\.id), [alarm.id])
    }

    func testFailedEditKeepsOriginal() async throws {
        let (service, scheduler) = fixture()
        let alarm = AlarmModel(date: .now.addingTimeInterval(3600))
        try await service.save(alarm)
        var changed = alarm
        changed.date.addTimeInterval(3600)
        scheduler.failNext = true
        do { try await service.save(changed, editing: true); XCTFail("Expected error") } catch AlarmError.schedule {}
        XCTAssertEqual(service.alarms, [alarm])
        XCTAssertEqual(scheduler.scheduled[alarm.id], alarm)
    }

    func testRejectPastAndKeepActiveSnooze() async throws {
        let (service, scheduler) = fixture()
        let alarm = AlarmModel(date: .now.addingTimeInterval(-10))
        do { try await service.save(alarm); XCTFail("Expected invalid date") } catch AlarmError.expired {}
        let context = service.store.container.viewContext
        try AlarmEntity.insert(in: context).apply(alarm)
        try context.save()
        scheduler.active.insert(alarm.id)
        await service.refresh()
        XCTAssertEqual(service.statuses[alarm.id], .active)
        scheduler.active.removeAll()
        await service.refresh()
        XCTAssertEqual(service.statuses[alarm.id], .expired)
        await service.postpone(alarm)
        let next = try XCTUnwrap(scheduler.scheduled[alarm.id])
        XCTAssertEqual(next.date.timeIntervalSinceNow, 300, accuracy: 3)
    }

    func testRefreshFailureAndRetry() async throws {
        let (service, scheduler) = fixture()
        let alarm = AlarmModel(date: .now.addingTimeInterval(3600))
        try await service.save(alarm)
        scheduler.scheduled.removeAll()
        scheduler.failNext = true
        await service.refresh()
        XCTAssertEqual(service.statuses[alarm.id], .failed)
        XCTAssertTrue(service.upcoming.isEmpty)
        await service.refresh()
        XCTAssertEqual(service.statuses[alarm.id], .scheduled)
        XCTAssertEqual(service.upcoming, [alarm])
    }

    func testCopyIsIndependentAndExpiresInOrder() async throws {
        let (service, scheduler) = fixture()
        let alarm = AlarmModel(date: .now.addingTimeInterval(3600), note: "Airport", sound: .radar)
        let copy = alarm.copy()
        XCTAssertNotEqual(copy.id, alarm.id)
        XCTAssertEqual(copy.note, alarm.note)
        XCTAssertEqual(copy.sound, alarm.sound)
        try await service.save(copy)
        try await service.save(alarm)
        XCTAssertEqual(service.upcoming, [alarm, copy])
        try await service.delete([alarm.id])
        XCTAssertEqual(service.upcoming, [copy])
        XCTAssertEqual(scheduler.scheduled.count, 1)
    }

    func testClockChangeAndNewYear() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let formatter = ISO8601DateFormatter()
        let winter = try XCTUnwrap(formatter.date(from: "2026-12-31T17:30:00Z"))
        let next = try XCTUnwrap(QuickDate.tomorrow.date(from: winter, time: winter, calendar: cal))
        XCTAssertEqual(cal.component(.year, from: next), 2027)
        let spring = try XCTUnwrap(formatter.date(from: "2026-03-07T07:30:00Z"))
        XCTAssertNil(QuickDate.tomorrow.date(from: spring, time: spring, calendar: cal))
        let fall = try XCTUnwrap(formatter.date(from: "2030-11-03T06:30:00Z"))
        let request = NotificationScheduler.request(AlarmModel(date: fall, note: "Flight"))
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.date, fall)
        XCTAssertEqual(request.content.body, "Flight")
        XCTAssertFalse(trigger.repeats)
    }

    func testAllSoundsArePlayable() throws {
        for sound in AlarmSound.allCases {
            let url = try XCTUnwrap(sound.url)
            let audio = try AVAudioPlayer(contentsOf: url)
            XCTAssertTrue(audio.duration > 0 && audio.duration < 30)
        }
    }

    func testMigrationAndRestart() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("MiraiAlert.sqlite")
        let bundle = Bundle(for: AlarmEntity.self)
        let modelURL = try XCTUnwrap(bundle.url(forResource: "MiraiAlert", withExtension: "mom", subdirectory: "MiraiAlert.momd"))
        let old = try XCTUnwrap(NSManagedObjectModel(contentsOf: modelURL))
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: old)
        let db = try coordinator.addPersistentStore(type: .sqlite, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        let id = UUID()
        let row = NSEntityDescription.insertNewObject(forEntityName: "AlarmEntity", into: context)
        row.setValue(id, forKey: "id")
        row.setValue(Date.now.addingTimeInterval(3600), forKey: "date")
        row.setValue("Old alarm", forKey: "note")
        try context.save()
        try coordinator.remove(db)
        let store = PersistenceController(storeURL: url)
        XCTAssertNil(store.loadError)
        let scheduler = PreviewScheduler()
        let service = AlarmService(store: store, scheduler: scheduler)
        await service.refresh()
        XCTAssertEqual(service.statuses[id], .confirm)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        let alarm = try XCTUnwrap(service.alarms.first)
        try await service.save(alarm, editing: true)
        try close(store)
        let reopened = AlarmService(store: PersistenceController(storeURL: url), scheduler: PreviewScheduler())
        await reopened.refresh()
        XCTAssertEqual(reopened.alarms.first?.note, "Old alarm")
        XCTAssertEqual(reopened.statuses[id], .scheduled)
        try close(reopened.store)
    }

    private func close(_ store: PersistenceController) throws {
        store.container.viewContext.reset()
        let coordinator = store.container.persistentStoreCoordinator
        for db in coordinator.persistentStores { try coordinator.remove(db) }
    }
}
