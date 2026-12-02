import Foundation
import HealthKit

/// Tohum'un içinden başlatılan antrenman (ör. yürüyüş). Fitness uygulamasını açmaya
/// gerek kalmadan süre tutulur ve bitince Sağlık'a antrenman olarak yazılır.
///
/// Telefon adımı ve mesafeyi zaten kendisi kaydeder; çift sayılmasın diye Tohum
/// yalnızca antrenmanın türünü, başlangıcını ve bitişini yazar.
enum WorkoutRecorder {
    /// Süren antrenman. Uygulama kapansa da kaybolmasın diye ayarlarda durur.
    struct Active: Codable, Equatable {
        var habitID: UUID
        var habitName: String
        var activityType: UInt
        var startedAt: Date
    }

    static let defaultsKey = "activeWorkout"
    static let uiTestStubArgument = "-uiTestingHealth"
    /// Bundan kısa antrenmanlar yanlışlıkla başlatılmış sayılır ve yazılmaz.
    static let minimumSeconds: TimeInterval = 60

    private static let store = HKHealthStore()

    static var isStub: Bool { ProcessInfo.processInfo.arguments.contains(uiTestStubArgument) }

    /// Gerçek Sağlık deposuna yazılabilir mi? Testlerde hayır.
    static var canWrite: Bool {
        SharedStore.currentMode == .cloud && HKHealthStore.isHealthDataAvailable()
    }

    /// "Antrenmanı başlat" seçeneği gösterilsin mi?
    static var isOffered: Bool { canWrite || isStub }

    static var active: Active? {
        get {
            guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
            return try? JSONDecoder().decode(Active.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: defaultsKey)
            } else {
                UserDefaults.standard.removeObject(forKey: defaultsKey)
            }
        }
    }

    /// Alışkanlık bir türe sınırlıysa o tür, değilse yürüyüş.
    static func activityType(for habit: Habit) -> UInt {
        habit.workoutTypeRaw > 0 ? UInt(habit.workoutTypeRaw) : WorkoutKind.walking.rawValue
    }

    static func isWorthSaving(start: Date, end: Date) -> Bool {
        end.timeIntervalSince(start) >= minimumSeconds
    }

    /// Yazma iznini ister ve antrenmanı başlatır. İzin verilmediyse false döner.
    @discardableResult
    static func start(for habit: Habit, now: Date = Date()) async -> Bool {
        if canWrite {
            do {
                // Nabız, mesafe, adım ve kalori yalnızca antrenman ekranında gösterilir;
                // okuma izni verilmese de antrenman başlar.
                try await store.requestAuthorization(
                    toShare: [HKObjectType.workoutType()],
                    read: Set([HKObjectType.workoutType(), HKQuantityType(.heartRate)]).union(WorkoutStats.readTypes)
                )
            } catch {
                return false
            }
            guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return false }
        } else if !isStub {
            return false
        }
        let type = activityType(for: habit)
        active = Active(habitID: habit.id, habitName: habit.name, activityType: type, startedAt: now)
        await MainActor.run {
            HeartRateMonitor.shared.reset()
            // Ekran testlerinde nabız görünümü de denensin.
            if isStub { HeartRateMonitor.shared.record(112) }
        }
        if canWrite, #available(iOS 26.0, *) {
            _ = await LiveWorkout.shared.start(configuration: configuration(for: type), at: now)
        }
        return true
    }

    /// Antrenmanı bitirmenin sonucu.
    enum FinishResult: Equatable {
        /// Sağlık'a yazıldı (ya da testte yazılmış sayıldı).
        case saved
        /// Bir dakikadan kısa olduğu için yazılmadı.
        case tooShort
        /// Yazılamadı: izin kapalı ya da Sağlık hata verdi.
        case failed
    }

    /// Antrenmanı bitirir ve Sağlık'a yazar.
    @discardableResult
    static func finish(now: Date = Date()) async -> FinishResult {
        guard let current = active else { return .failed }
        active = nil
        guard isWorthSaving(start: current.startedAt, end: now) else { return .tooShort }
        guard canWrite else { return isStub ? .saved : .failed }

        // Canlı oturum açıksa antrenmanı o kaydeder (nabız gibi ölçümlerle birlikte).
        if #available(iOS 26.0, *), LiveWorkout.shared.isRunning {
            if await LiveWorkout.shared.finish(at: now) { return .saved }
        }

        let configuration = configuration(for: current.activityType)
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: current.startedAt)
            try await builder.endCollection(at: now)
            _ = try await builder.finishWorkout()
            return .saved
        } catch {
            return .failed
        }
    }

    /// Antrenmanı Sağlık'a yazmadan bırakır.
    static func discard() {
        active = nil
        if #available(iOS 26.0, *) { LiveWorkout.shared.discard() }
    }

    /// Uygulama açılırken: sistemde süren canlı oturum varsa yeniden bağlanır.
    static func recoverLiveSession() async {
        guard canWrite else { return }
        if #available(iOS 26.0, *) { await LiveWorkout.shared.recover(keeping: active != nil) }
    }

    static func configuration(for activityType: UInt) -> HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = HKWorkoutActivityType(rawValue: activityType) ?? .walking
        // Yalnızca açık havada yapılan türler "dış mekân" yazılır; yoga ya da kuvvet antrenmanı öyle görünmesin.
        let outdoorKinds: [WorkoutKind] = [.walking, .running, .cycling, .hiking]
        configuration.locationType = outdoorKinds.contains { $0.rawValue == activityType } ? .outdoor : .unknown
        return configuration
    }
}
