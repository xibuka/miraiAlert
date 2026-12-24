import CoreData
import OSLog

@MainActor
final class PersistenceController {
    let container: NSPersistentContainer
    private(set) var loadError: Error?

    init(inMemory: Bool = false, storeURL: URL? = nil) {
        container = NSPersistentContainer(name: "MiraiAlert")
        let description = container.persistentStoreDescriptions[0]
        description.shouldAddStoreAsynchronously = false
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        if inMemory { description.type = NSInMemoryStoreType }
        if let storeURL { description.url = storeURL }
        if !inMemory {
            // Preserve compatibility with local stores created by the 1.2 beta.
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        }
        container.loadPersistentStores { [weak self] _, error in
            self?.loadError = error
            if let error { Logger().error("Store unavailable: \(error.localizedDescription)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }
}
