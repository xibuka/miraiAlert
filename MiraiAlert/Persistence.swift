import CoreData
import OSLog

@MainActor
final class PersistenceController {
    let container: NSPersistentCloudKitContainer
    private(set) var loadError: Error?
    let usesCloud: Bool

    init(inMemory: Bool = false, cloud: Bool = false, storeURL: URL? = nil) {
        usesCloud = cloud && !inMemory
        container = NSPersistentCloudKitContainer(name: "MiraiAlert")
        let description = container.persistentStoreDescriptions[0]
        description.shouldAddStoreAsynchronously = false
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        if inMemory { description.type = NSInMemoryStoreType }
        if let storeURL { description.url = storeURL }
        description.cloudKitContainerOptions = usesCloud
            ? NSPersistentCloudKitContainerOptions(containerIdentifier: "iCloud.blog.wenhan.MiraiAlert") : nil
        if !inMemory {
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        }
        container.loadPersistentStores { [weak self] _, error in
            self?.loadError = error
            if let error { Logger().error("Store unavailable: \(error.localizedDescription)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }
}
