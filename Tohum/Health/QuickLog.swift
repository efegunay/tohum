import Foundation
import HealthKit
import SwiftData
import WidgetKit

/// Su ve kafein hızlı ekleme. Sayaç telefonda tutulur; kullanıcı açarsa her ekleme
/// Sağlık'a da yazılır (varsayılan kapalı). Tohum yalnızca kendi yazdığı kaydı siler.
enum QuickLog {
    static let healthKey = "healthWriteIntake"
    /// Kafein için sık anılan günlük üst sınır (yetişkinler), miligram.
    static let caffeineGuide: Double = 400

    static var writesToHealth: Bool { UserDefaults.standard.bool(forKey: healthKey) }

    private static let store = HKHealthStore()

    static func today(now: Date = Date(), calendar: Calendar = .current) -> IntakeDay {
        IntakeStore.today(now: now, calendar: calendar)
    }

    private static func save(_ day: IntakeDay) {
        IntakeStore.save(day)
        WidgetCenter.shared.reloadTimelines(ofKind: "WaterWidget")
        ControlCenter.shared.reloadControls(ofKind: "com.efegunay.tohum.waterControl")
    }

    /// Su widget'ındaki düğme uygulamayı arka planda uyandırır; ekleme buradan,
    /// damla düğmesiyle aynı yoldan geçer (Sağlık'a yazma ve suya bağlı alışkanlık).
    @MainActor
    static func installWidgetBridge() {
        IntakeBridge.addWater = { milliliters in
            let drink = QuickDrink.water.first { $0.amount == milliliters }
                ?? QuickDrink(id: "water-\(Int(milliliters))", kind: .water, amount: milliliters, symbol: "drop")
            await add(drink)
            await HealthSync.syncToday(in: SharedStore.container.mainContext)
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
