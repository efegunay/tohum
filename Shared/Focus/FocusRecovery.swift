import Foundation
import SwiftData

/// Açık bir odak oturumunun diske yazılan özeti. Uygulama oturum sırasında
/// kapanırsa (sistem tarafından ya da elle) bir sonraki açılışta buradan kurtarılır.
struct FocusSnapshot: Codable, Equatable, Identifiable {
    var habitID: UUID
    var habitName: String
    var startedAt: Date
    /// Sayaç, `savedAt` anındaki değerleriyle.
    var timer: FocusTimerState
    var isOnBreak: Bool = false
    var breakStartedAt: Date?
    var finishedBreakSeconds: [Int] = []
    var workedAtLastBreak: Int = 0
    var note: String = ""
    var savedAt: Date

    var id: UUID { habitID }

    /// Kilit ekranındaki sayaç hâlâ duruyorsa değerleri ondan günceller:
    /// uygulama kapalıyken de saymaya devam etmiştir. Yoksa son kayıt geçerlidir.
    /// Kronometre ve süre aşımı sınırsız sayar; uygulama kapalıyken en fazla bu kadar sayılır.
    static let maxUnattendedSeconds: TimeInterval = 4 * 3600

    func caughtUp(live: FocusActivityAttributes.ContentState?, now: Date) -> FocusSnapshot {
        guard let live else { return self }
        var copy = self
        let reference = live.countsDown ? now : min(now, savedAt.addingTimeInterval(Self.maxUnattendedSeconds))
        copy.timer.sync(from: live, now: reference)
        if live.phase == .onBreak {
            copy.isOnBreak = true
            copy.breakStartedAt = live.pausedAt ?? breakStartedAt ?? now
        } else {
            copy.isOnBreak = false
            copy.breakStartedAt = nil
        }
        copy.savedAt = now
        return copy
    }

    /// Kaydedilecek molalar: bitenler ve (varsa) `endedAt` anında süren mola.
    func breakSeconds(endedAt: Date) -> [Int] {
        guard isOnBreak, let breakStartedAt else { return finishedBreakSeconds }
        return finishedBreakSeconds + [max(0, Int(endedAt.timeIntervalSince(breakStartedAt)))]
    }

    var workedMinutes: Int { FocusSession.minutes(fromSeconds: timer.workedSeconds) }
}

enum FocusRecovery {
    static let defaultsKey = "focus.snapshot"

    /// Ekran testlerinde veritabanı her açılışta sıfırlanır; kurtarılacak alışkanlık kalmaz.
    static var isEnabled: Bool {
        !ProcessInfo.processInfo.arguments.contains("-uiTesting")
    }

    static func load(from defaults: UserDefaults = .standard) -> FocusSnapshot? {
        guard let data = defaults.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(FocusSnapshot.self, from: data)
    }

    static func store(_ snapshot: FocusSnapshot, in defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    static func clear(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }

    /// Yarım kalan oturumu olduğu kadarıyla kaydeder. Alışkanlık işaretlenmez.
    @discardableResult
    static func saveInterrupted(
        _ snapshot: FocusSnapshot,
        habit: Habit,
        pendingBreakSeconds: [Int] = [],
        in context: ModelContext
    ) -> FocusSession {
        var merged = snapshot
        merged.finishedBreakSeconds += pendingBreakSeconds
        return FocusSessionRecorder.save(
            habit: habit,
            startedAt: snapshot.startedAt,
            endedAt: snapshot.savedAt,
            timer: snapshot.timer,
            breakSeconds: merged.breakSeconds(endedAt: snapshot.savedAt),
            completed: false,
            note: snapshot.note,
            in: context
        )
    }
}
