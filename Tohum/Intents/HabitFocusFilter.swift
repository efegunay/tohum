import AppIntents
import WidgetKit

/// Ayarlar > Odak > (bir mod) > Odak Filtreleri altında görünür: o mod açıkken
/// Tohum yalnızca seçilen alışkanlıkları gösterir. Mod kapanınca sistem bu niyeti
/// boş seçimle yeniden çalıştırır ve filtre kalkar.
struct HabitFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Alışkanlıkları filtrele"
    static var description: IntentDescription? = IntentDescription("Bu Odak açıkken Tohum'da yalnızca seçtiğin alışkanlıklar görünür.")

    @Parameter(title: "Gösterilecek alışkanlıklar")
    var habits: [HabitEntity]?

    var displayRepresentation: DisplayRepresentation {
        let count = habits?.count ?? 0
        return DisplayRepresentation(title: count == 0 ? "Bütün alışkanlıklar" : "\(count) alışkanlık")
    }

    func perform() async throws -> some IntentResult {
        FocusFilterStore.habitIDs = Set((habits ?? []).map(\.id))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
