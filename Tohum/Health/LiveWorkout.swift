import Foundation
import HealthKit

/// Antrenman sırasında ölçülen nabız. Telefonun kendi nabız sensörü yoktur; değer
/// AirPods Pro 3, Apple Watch ya da bağlı bir nabız bandından gelir.
@Observable
final class HeartRateMonitor {
    static let shared = HeartRateMonitor()

    /// Son ölçüm (atım/dakika). Ölçüm yoksa nil.
    var current: Double?
    private(set) var readings: [Double] = []

    var average: Double? { HeartRateMath.average(readings) }

    func record(_ bpm: Double) {
        guard HeartRateMath.isPlausible(bpm) else { return }
        current = bpm
        readings.append(bpm)
    }

    func reset() {
        current = nil
        readings = []
    }
}

enum HeartRateMath {
    /// Sensör hatası sayılmayacak aralık.
    static func isPlausible(_ bpm: Double) -> Bool { bpm >= 30 && bpm <= 230 }

    static func average(_ readings: [Double]) -> Double? {
        let valid = readings.filter(isPlausible)
        guard !valid.isEmpty else { return nil }
        return valid.reduce(0, +) / Double(valid.count)
    }

    /// "112" gibi tam sayı metni.
    static func text(_ bpm: Double) -> String { "\(Int(bpm.rounded()))" }
}

/// iOS 26 ile telefonda da canlı antrenman oturumu açılabiliyor. Oturum açıkken sistem,
/// takılı AirPods Pro 3 gibi sensörlerden nabzı sık ölçer ve antrenmana ekler.
/// Oturum açılamazsa ya da uygulama kapanırsa `WorkoutRecorder` eski yola (yalnızca
/// başlangıç ve bitiş yazılır) döner; bu yüzden buradaki her hata sessizce geçilir.
@available(iOS 26.0, *)
final class LiveWorkout: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    static let shared = LiveWorkout()

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    var isRunning: Bool { session != nil && builder != nil }

    func start(configuration: HKWorkoutConfiguration, at date: Date) async -> Bool {
        guard !isRunning else { return true }
        guard let session = try? HKWorkoutSession(healthStore: store, configuration: configuration) else { return false }
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
        session.delegate = self
        builder.delegate = self
        session.startActivity(with: date)
        do {
            try await builder.beginCollection(at: date)
            self.session = session
            self.builder = builder
            return true
        } catch {
            // Başlamış oturum açık kalmasın; yoksa sistem antrenmanı sürüyor sanar.
            session.end()
            builder.discardWorkout()
            return false
        }
    }

    /// Oturumu bitirir ve antrenmanı Sağlık'a kaydeder.
    func finish(at date: Date) async -> Bool {
        guard let session, let builder else { return false }
        self.session = nil
        self.builder = nil
        session.stopActivity(with: date)
        do {
            try await builder.endCollection(at: date)
            _ = try await builder.finishWorkout()
            session.end()
            return true
        } catch {
            session.end()
            return false
        }
    }

    func discard() {
        guard let session, let builder else { return }
        self.session = nil
        self.builder = nil
        session.end()
        builder.discardWorkout()
    }

    /// Uygulama antrenman sürerken kapandıysa sistemin tuttuğu oturuma yeniden bağlanır.
    /// Tohum'da süren antrenman kalmadıysa sahipsiz oturumu kapatır.
    func recover(keeping: Bool) async {
        guard !isRunning, let recovered = try? await store.recoverActiveWorkoutSession() else { return }
        let builder = recovered.associatedWorkoutBuilder()
        guard keeping else {
            recovered.end()
            builder.discardWorkout()
            return
        }
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: recovered.workoutConfiguration)
        recovered.delegate = self
        builder.delegate = self
        session = recovered
        self.builder = builder
    }

    // MARK: HKLiveWorkoutBuilderDelegate

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let quantity = workoutBuilder.statistics(for: heartRate)?.mostRecentQuantity() else { return }
        let bpm = quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        Task { @MainActor in HeartRateMonitor.shared.record(bpm) }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    // MARK: HKWorkoutSessionDelegate

    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
}
