import AppIntents
import SwiftUI
import WidgetKit

/// Kilit ekranının alt köşeleri, Denetim Merkezi ve Eylem Düğmesi için: tek dokunuşla su ekler.
/// Düğmenin altında bugünkü toplam görünür.
struct WaterControl: ControlWidget {
    nonisolated static let kind = "com.efegunay.tohum.waterControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: Provider()) { value in
            ControlWidgetButton(action: AddWaterIntent(milliliters: value.milliliters)) {
                Label {
                    Text("+\(value.milliliters) ml")
                    Text(verbatim: "\(WaterFormat.liters(value.liters)) L")
                } icon: {
                    Image(systemName: "drop.fill")
                }
            }
            .tint(.blue)
        }
        .displayName("Su ekle")
        .description("Tek dokunuşla bugünkü suya ekle.")
    }

    struct Value {
        var milliliters: Int
        var liters: Double
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: WaterControlConfiguration) -> Value {
            Value(milliliters: configuration.amount.milliliters, liters: 1.2)
        }

        func currentValue(configuration: WaterControlConfiguration) async throws -> Value {
            Value(milliliters: configuration.amount.milliliters, liters: IntakeStore.today().waterLiters)
        }
    }
}

/// Düğmenin her dokunuşta eklediği miktar.
enum WaterAmount: String, AppEnum {
    case glass, largeGlass, bottle

    var milliliters: Int {
        switch self {
        case .glass: 200
        case .largeGlass: 330
        case .bottle: 500
        }
    }

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Miktar"
    static let caseDisplayRepresentations: [WaterAmount: DisplayRepresentation] = [
        .glass: "Bardak (200 ml)",
        .largeGlass: "Büyük bardak (330 ml)",
        .bottle: "Şişe (500 ml)",
    ]
}

struct WaterControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Su ekle"

    @Parameter(title: "Miktar", default: .glass)
    var amount: WaterAmount
}
