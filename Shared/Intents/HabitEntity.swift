import AppIntents
import Foundation
import SwiftData

/// Siri, Kısayollar, Denetim Merkezi ve Odak filtrelerinin gördüğü alışkanlık.
struct HabitEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Alışkanlık"
    static var defaultQuery = HabitEntityQuery()

    var id: UUID
    var name: String
    var icon: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: icon))
    }

    init(id: UUID, name: String, icon: String) {
        self.id = id
        self.name = name
        self.icon = icon
    }

    init(_ habit: Habit) {
        self.init(id: habit.id, name: habit.name, icon: habit.icon)
    }
}

struct HabitEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        let wanted = Set(identifiers)
        return HabitIntentStore.activeHabits().filter { wanted.contains($0.id) }.map(HabitEntity.init)
    }

    func entities(matching string: String) async throws -> [HabitEntity] {
        HabitIntentStore.activeHabits()
            .filter { $0.name.localizedCaseInsensitiveContains(string) }
            .map(HabitEntity.init)
    }

    func suggestedEntities() async throws -> [HabitEntity] {
        HabitIntentStore.activeHabits().map(HabitEntity.init)
    }
}

/// Niyetlerin (intent) veritabanına erişimi. Uygulama dışında (Siri, widget) da çalışır.
enum HabitIntentStore {
    static func activeHabits() -> [Habit] {
        HabitActions.activeHabits(in: ModelContext(SharedStore.container))
    }

    static func habit(id: UUID, in context: ModelContext) -> Habit? {
        var descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
