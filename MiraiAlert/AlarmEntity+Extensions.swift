import CoreData

extension AlarmEntity {
    static func insert(in context: NSManagedObjectContext) throws -> AlarmEntity {
        guard let description = NSEntityDescription.entity(forEntityName: "AlarmEntity", in: context) else {
            throw AlarmError.invalidData
        }
        return AlarmEntity(entity: description, insertInto: context)
    }

    var model: AlarmModel? {
        guard let id, let date else { return nil }
        return AlarmModel(id: id, date: date, note: note ?? "",
                          sound: AlarmSound(rawValue: soundName ?? "") ?? .standard,
                          isEnabled: isEnabled, confirmed: confirmed)
    }

    func apply(_ model: AlarmModel) {
        id = model.id
        date = model.date
        note = model.note.isEmpty ? nil : model.note
        soundName = model.sound.rawValue
        isEnabled = model.isEnabled
        confirmed = model.confirmed
    }
}
