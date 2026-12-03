import Foundation

/// Bir Odak modu (ör. İş, Uyku) açıkken hangi alışkanlıkların gösterileceği.
/// Ayar, sistemin Odak filtresi tarafından yazılır ve bu cihaza özeldir.
enum FocusFilterStore {
    static let key = "focusFilterHabitIDs"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: SharedStore.appGroupID) ?? .standard
    }

    /// Boşsa filtre yok: bütün alışkanlıklar görünür.
    static var habitIDs: Set<UUID> {
        get {
            // Odak filtresi modülü kapalıysa filtre uygulanmaz.
            guard AppModules.isOn(.focusFilter) else { return [] }
            return Set((defaults.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:)))
        }
        set { defaults.set(newValue.map(\.uuidString).sorted(), forKey: key) }
    }

    /// Filtre açıksa yalnızca seçilen alışkanlıklar kalır. Seçilenlerin hiçbiri
    /// artık yoksa (silinmişse) liste boş kalmasın diye hepsi gösterilir.
    static func visible<T>(_ items: [T], ids: Set<UUID>, id: (T) -> UUID) -> [T] {
        guard !ids.isEmpty else { return items }
        let filtered = items.filter { ids.contains(id($0)) }
        return filtered.isEmpty ? items : filtered
    }
}
