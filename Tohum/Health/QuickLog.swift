import Foundation
import HealthKit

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

/// Su ve kafein hızlı ekleme. Sayaç telefonda tutulur; kullanıcı açarsa her ekleme
/// Sağlık'a da yazılır (varsayılan kapalı). Tohum yalnızca kendi yazdığı kaydı siler.
enum QuickLog {
    static let healthKey = "healthWriteIntake"
    static let storageKey = "intakeDay"
    /// Kafein için sık anılan günlük üst sınır (yetişkinler), miligram.
    static let caffeineGuide: Double = 400

    static var writesToHealth: Bool { UserDefaults.standard.bool(forKey: healthKey) }

    private static let store = HKHealthStore()
    /// Testlerde sayaç diske yazılmaz; her açılışta sıfırdan başlar.
    private static var memory: IntakeDay?
    private static var usesMemory: Bool { SharedStore.currentMode == .memory }

    static func today(now: Date = Date(), calendar: Calendar = .current) -> IntakeDay {
        let empty = IntakeDay(day: calendar.startOfDay(for: now))
        if usesMemory { return (memory ?? empty).rolled(to: now, calendar: calendar) }
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode(IntakeDay.self, from: data) else { return empty }
        return saved.rolled(to: now, calendar: calendar)
    }

    private static func save(_ day: IntakeDay) {
        if usesMemory {
            memory = day
        } else if let data = try? JSONEncoder().encode(day) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    static func sampleType(for kind: IntakeKind) -> HKQuantityType {
        HKQuantityType(kind == .water ? .dietaryWater : .dietaryCaffeine)
    }

    /// İçeceği sayaca ekler; ayar açıksa Sağlık'a da yazar. Güncel günü döndürür.
    @discardableResult
    static func add(_ drink: QuickDrink, now: Date = Date()) async -> IntakeDay {
        var entry = IntakeDay.Entry(kind: drink.kind, amount: drink.amount, date: now)
        if writesToHealth, HealthWriter.isAvailable {
            let unit: HKUnit = drink.kind == .water ? .literUnit(with: .milli) : .gramUnit(with: .milli)
            let sample = HKQuantitySample(
                type: sampleType(for: drink.kind),
                quantity: HKQuantity(unit: unit, doubleValue: drink.amount),
                start: now,
                end: now
            )
            if (try? await store.save(sample)) != nil {
                entry.sampleID = sample.uuid
            }
        }
        var day = today(now: now)
        day.entries.append(entry)
        save(day)
        return day
    }

    /// Son eklemeyi geri alır; Sağlık'a yazıldıysa oradan da siler.
    @discardableResult
    static func undoLast(now: Date = Date()) async -> IntakeDay {
        var day = today(now: now)
        guard let last = day.entries.popLast() else { return day }
        save(day)
        if let sampleID = last.sampleID, HealthWriter.isAvailable {
            _ = try? await store.deleteObjects(
                of: sampleType(for: last.kind),
                predicate: HKQuery.predicateForObject(with: sampleID)
            )
        }
        return day
    }
}
