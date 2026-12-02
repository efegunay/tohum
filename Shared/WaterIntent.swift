import AppIntents
import WidgetKit

/// Su widget'ındaki düğme. `LiveActivityIntent` olduğu için sistem onu uygulamanın sürecinde
/// çalıştırır (uygulama arka planda uyanır); böylece ekleme Sağlık'a yazılabilir ve suya
/// bağlı alışkanlık hemen güncellenir. Uygulamaya ulaşılamazsa yalnızca sayaca eklenir.
struct AddWaterIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Su ekle"
    static var description = IntentDescription("Bugünkü suya ekler.")

    @Parameter(title: "Mililitre", default: 200)
    var milliliters: Int

    init() {}

    init(milliliters: Int) {
        self.milliliters = milliliters
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let amount = Double(milliliters)
        guard amount > 0, amount <= 5000 else { return .result() }
        if let addWater = IntakeBridge.addWater {
            await addWater(amount)
        } else {
            IntakeStore.appendLocally(kind: .water, amount: amount)
        }
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadControls(ofKind: "com.efegunay.tohum.waterControl")
        return .result()
    }
}
