import Foundation
import HealthKit
import SwiftData

/// Uygulama kapalıyken de Sağlık verisindeki değişiklikleri dinler. Telefon yeni
/// veri geldiğinde uygulamayı arka planda kısa süreliğine uyandırır; o sırada
/// hedefe ulaşan alışkanlıklar işaretlenir, widget yenilenir ve istenirse bildirim gönderilir.
///
/// iOS bu uyandırmaları kendisi zamanlar: adım gibi veriler için en fazla saatte bir.
@MainActor
final class HealthBackground {
    static let shared = HealthBackground()

    private let store = HKHealthStore()
    private var queries: [HealthMetric: HKObserverQuery] = [:]

    /// Alışkanlıkların bağlı olduğu Sağlık verileri. Yalnızca hesap yapar, ana iş parçacığına bağlı değildir.
    nonisolated static func metrics(for habits: [Habit]) -> Set<HealthMetric> {
        Set(habits.filter { !$0.isArchived }.compactMap { HealthMetric(typeIdentifier: $0.healthKitTypeIdentifier) })
    }

    /// Dinlenen verileri alışkanlıkların şu anki durumuna getirir. Açılışta, bir
    /// alışkanlık kaydedildiğinde ve iCloud'dan değişiklik geldiğinde çağrılır.
    func refresh() {
        // Testlerde gerçek Sağlık verisine dokunulmaz.
        guard SharedStore.currentMode == .cloud, HKHealthStore.isHealthDataAvailable() else { return }
        let habits = (try? SharedStore.container.mainContext.fetch(FetchDescriptor<Habit>())) ?? []
        let wanted = Self.metrics(for: habits)

        for (metric, query) in queries where !wanted.contains(metric) {
            store.stop(query)
            queries[metric] = nil
            // Aynı Sağlık türünü dinleyen başka bir veri kaldıysa (ör. uyku süresi ve yatış saati) teslim açık kalır.
            if !wanted.contains(where: { $0.sampleType == metric.sampleType }) {
                store.disableBackgroundDelivery(for: metric.sampleType) { _, _ in }
            }
        }
        for metric in wanted where queries[metric] == nil {
            start(metric)
        }
    }

    private func start(_ metric: HealthMetric) {
        let type = metric.sampleType
        let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            Task { @MainActor in
                if error != nil {
                    // İzin henüz verilmemiş olabilir; bir sonraki `refresh` yeniden dener.
                    HealthBackground.shared.queries[metric] = nil
                } else {
                    await HealthBackground.shared.handleUpdate()
                }
                // Telefona işin bittiğini haber verir; verilmezse uyandırmalar seyrekleşir.
                completion()
            }
        }
        queries[metric] = query
        store.execute(query)
        // Adım gibi sık değişen verilerde iOS en fazla saatte bir uyandırır; uyku ve antrenman hemen bildirilir.
        store.enableBackgroundDelivery(for: type, frequency: metric.quantity == nil ? .immediate : .hourly) { _, _ in }
    }

    private func handleUpdate() async {
        let reached = await HealthSync.syncTodayDetailed(in: SharedStore.container.mainContext)
        for goal in reached {
            await HealthGoalNotifier.notify(goal)
        }
    }
}
