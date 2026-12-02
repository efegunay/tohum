import Foundation

/// Hızlı eklenen içecek türü.
enum IntakeKind: String, Codable {
    case water
    case caffeine
}

/// Tek dokunuşla eklenen içecek. Su mililitre, kafein miligram olarak tutulur.
struct QuickDrink: Identifiable, Equatable {
    var id: String
    var kind: IntakeKind
    var amount: Double
    var symbol: String

    var title: String {
        switch id {
        case "water-200": String(localized: "Bardak")
        case "water-330": String(localized: "Büyük bardak")
        case "water-500": String(localized: "Şişe")
        case "caffeine-tea": String(localized: "Çay")
        case "caffeine-turkish": String(localized: "Türk kahvesi")
        case "caffeine-espresso": String(localized: "Espresso")
        case "caffeine-filter": String(localized: "Filtre kahve")
        default: String(localized: "Enerji içeceği")
        }
    }

    /// "200 ml" ya da "95 mg".
    var amountText: String {
        "\(Int(amount)) \(kind == .water ? "ml" : "mg")"
    }

    static let water: [QuickDrink] = [
        QuickDrink(id: "water-200", kind: .water, amount: 200, symbol: "drop"),
        QuickDrink(id: "water-330", kind: .water, amount: 330, symbol: "drop.fill"),
        QuickDrink(id: "water-500", kind: .water, amount: 500, symbol: "waterbottle"),
    ]

    /// Kafein miktarları yaklaşık, yaygın porsiyon değerleridir.
    static let caffeine: [QuickDrink] = [
        QuickDrink(id: "caffeine-tea", kind: .caffeine, amount: 30, symbol: "cup.and.saucer"),
        QuickDrink(id: "caffeine-turkish", kind: .caffeine, amount: 60, symbol: "cup.and.saucer.fill"),
        QuickDrink(id: "caffeine-espresso", kind: .caffeine, amount: 65, symbol: "cup.and.saucer.fill"),
        QuickDrink(id: "caffeine-filter", kind: .caffeine, amount: 95, symbol: "mug"),
        QuickDrink(id: "caffeine-energy", kind: .caffeine, amount: 80, symbol: "bolt"),
    ]
}

/// Bir günün hızlı eklemeleri.
struct IntakeDay: Codable, Equatable {
    struct Entry: Codable, Equatable {
        var kind: IntakeKind
        var amount: Double
        var date: Date
        /// Sağlık'a yazıldıysa oradaki kaydın kimliği (geri alırken silinir).
        var sampleID: UUID?
    }

    var day: Date
    var entries: [Entry] = []

    func total(_ kind: IntakeKind) -> Double {
        entries.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount }
    }

    /// Su toplamı litre olarak.
    var waterLiters: Double { total(.water) / 1000 }

    /// Kayıt başka bir güne aitse boş bir gün döner.
    func rolled(to now: Date, calendar: Calendar = .current) -> IntakeDay {
        calendar.isDate(day, inSameDayAs: now) ? self : IntakeDay(day: calendar.startOfDay(for: now))
    }
}

/// Günün hızlı eklemelerinin saklandığı yer. Uygulama ve widget ortak klasördeki ayarları
/// kullanır; böylece widget'taki su düğmesi ile uygulamadaki damla düğmesi aynı sayacı görür.
enum IntakeStore {
    static let storageKey = "intakeDay"
    /// Testlerde sayaç diske yazılmaz; her açılışta sıfırdan başlar.
    private static var memory: IntakeDay?
    private static var usesMemory: Bool { SharedStore.currentMode == .memory }

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: SharedStore.appGroupID) ?? .standard
    }

    static func today(now: Date = Date(), calendar: Calendar = .current) -> IntakeDay {
        let empty = IntakeDay(day: calendar.startOfDay(for: now))
        if usesMemory { return (memory ?? empty).rolled(to: now, calendar: calendar) }
        // Önceki sürüm sayacı yalnızca uygulamanın kendi ayarlarında tutuyordu.
        let data = defaults.data(forKey: storageKey) ?? UserDefaults.standard.data(forKey: storageKey)
        guard let data, let saved = try? JSONDecoder().decode(IntakeDay.self, from: data) else { return empty }
        return saved.rolled(to: now, calendar: calendar)
    }

    static func save(_ day: IntakeDay) {
        if usesMemory {
            memory = day
        } else if let data = try? JSONEncoder().encode(day) {
            defaults.set(data, forKey: storageKey)
        }
    }

    /// Sağlık'a yazmadan sayaca ekler (widget uygulamaya ulaşamazsa kullanılır).
    @discardableResult
    static func appendLocally(kind: IntakeKind, amount: Double, now: Date = Date()) -> IntakeDay {
        var day = today(now: now)
        day.entries.append(IntakeDay.Entry(kind: kind, amount: amount, date: now))
        save(day)
        return day
    }
}

/// Widget'taki su düğmesinin uygulamaya köprüsü. Uygulama açılışta işleyiciyi kurar;
/// işleyici Sağlık'a yazar ve suya bağlı alışkanlığı günceller.
enum IntakeBridge {
    @MainActor static var addWater: ((Double) async -> Void)?
}
