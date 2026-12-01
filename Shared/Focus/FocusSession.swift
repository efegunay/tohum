import Foundation
import SwiftData

/// Bir odak oturumunun kaydı: hangi alışkanlık için, ne kadar çalışıldı.
/// CloudKit kuralları (bkz. Habit.swift): her alanın varsayılanı var ya da opsiyonel.
@Model
final class FocusSession {
    var id: UUID = UUID()
    /// Oturumun ait olduğu alışkanlık. Alışkanlık silinse de kayıt kalır.
    var habitID: UUID?
    var startedAt: Date = Date()
    var endedAt: Date?
    /// Planlanan süre (dakika). 0 = süre tutmadan (kronometre).
    var plannedMinutes: Int = 0
    /// Gerçekte çalışılan süre (dakika), molalar hariç.
    var actualMinutes: Int = 0
    /// Oturum "Tamamladım" ile mi bitti?
    var completed: Bool = false
    var breakCount: Int = 0
    var breakMinutes: Int = 0
    /// Oturum sırasında alınan kısa not. Boş olabilir.
    var note: String = ""

    init(habitID: UUID?, startedAt: Date, plannedMinutes: Int) {
        self.habitID = habitID
        self.startedAt = startedAt
        self.plannedMinutes = plannedMinutes
    }
}

extension FocusSession {
    /// Saniyeyi kayıt için dakikaya çevirir: hiç çalışılmadıysa 0, yoksa en az 1.
    static func minutes(fromSeconds seconds: Int) -> Int {
        seconds > 0 ? max(1, Int((Double(seconds) / 60).rounded())) : 0
    }

    /// Kısa ve okunaklı süre: "25 dk", "1 sa 5 dk", "2 sa". Sistemin dar biçimi Türkçede
    /// "25d" yazıyordu; uygulamanın geri kalanı gibi "dk" kullanılır.
    static func durationText(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        let minuteText = "\(rest) \(String(localized: "dk"))"
        guard hours > 0 else { return minuteText }
        let hourText = "\(hours) \(String(localized: "sa"))"
        return rest > 0 ? "\(hourText) \(minuteText)" : hourText
    }

    /// Bir alışkanlığa bugüne kadar verilen toplam odak süresi (dakika).
    static func totalMinutes(for habitID: UUID, in context: ModelContext) -> Int {
        let descriptor = FetchDescriptor<FocusSession>(predicate: #Predicate { $0.habitID == habitID })
        return ((try? context.fetch(descriptor)) ?? []).reduce(0) { $0 + $1.actualMinutes }
    }
}
