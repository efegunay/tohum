import SwiftUI
import SwiftData

/// İstatistik ekranının üstündeki "Bu hafta" kartı ve Sağlık içgörüleri.
struct WeeklyInsightsSections: View {
    let habits: [Habit]
    /// Sağlık geçmişi üst ekranda bir kez yüklenir. Burada yüklenince bölüm listede her
    /// göründüğünde yeniden yükleniyor, liste kayarken boyu değişip yukarı atıyordu.
    let history: [HealthMetric: [Date: Double]]
    @Query private var sessions: [FocusSession]
    @AppStorage(HealthInsights.defaultsKey) private var insightsEnabled = false

    private var habitDays: [InsightMath.HabitDays] {
        habits.map { InsightMath.HabitDays(createdAt: $0.createdAt, completedDays: $0.completedDays) }
    }

    private var focusByDay: [Date: Int] {
        var result: [Date: Int] = [:]
        for session in sessions {
            result[Calendar.current.startOfDay(for: session.endedAt ?? session.startedAt), default: 0] += session.actualMinutes
        }
        return result
    }

    private var summary: InsightMath.WeeklySummary {
        InsightMath.weeklySummary(
            habits: habitDays,
            focusMinutesByDay: focusByDay,
            // İçgörüler kapatıldıysa önceden yüklenen Sağlık verisi kartta kalmasın.
            sleepHours: insightsEnabled ? history[.sleepHours] ?? [:] : [:],
            steps: insightsEnabled ? history[.steps] ?? [:] : [:],
            today: Date()
        )
    }

    private var correlations: [InsightMath.Correlation] {
        let completion = InsightMath.completionByDay(
            habits: habitDays, days: HealthInsights.windowDays, endingAt: Date(), includeToday: false
        )
        return HealthInsights.metrics.compactMap { metric in
            guard let values = history[metric], !values.isEmpty else { return nil }
            // Kullanıcının bu veriye bağlı bir alışkanlığı varsa onun hedefi eşik olur.
            let own = habits.first { HealthMetric(typeIdentifier: $0.healthKitTypeIdentifier) == metric }?.targetValue
            return InsightMath.correlation(metric: metric, threshold: own ?? metric.defaultTarget, completion: completion, values: values)
        }
    }

    var body: some View {
        Section {
            WeeklySummaryCard(summary: summary)
        } header: {
            Text("Bu hafta")
        }
        if insightsEnabled {
            Section {
                let found = correlations
                if found.isEmpty {
                    Text("İçgörüler için birkaç günlük veri gerekiyor. Alışkanlıklarını işaretlemeye devam et, burası kendiliğinden dolacak.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("insightsEmpty")
                } else {
                    ForEach(found, id: \.metric) { item in
                        InsightRow(item: item)
                    }
                }
            } header: {
                Text("İçgörüler")
            } footer: {
                Text("Son 30 günün verisinden telefonunda hesaplanır. Bunlar birer ilişkidir, kesin neden değildir.")
            }
        }
    }

    static func loadHistory() async -> [HealthMetric: [Date: Double]] {
        var loaded: [HealthMetric: [Date: Double]] = [:]
        for metric in HealthInsights.metrics {
            loaded[metric] = await HealthInsights.reader.dailyValues(for: metric, days: HealthInsights.windowDays, now: Date())
        }
        return loaded
    }
}

private struct WeeklySummaryCard: View {
    let summary: InsightMath.WeeklySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                tile(
                    value: summary.completionRate.map { Text($0, format: .percent.precision(.fractionLength(0))) } ?? Text(verbatim: "–"),
                    label: Text("Tamamlama")
                )
                Divider()
                tile(value: Text(verbatim: "\(summary.marks)"), label: Text("İşaret"))
                Divider()
                tile(
                    value: Text(verbatim: FocusSession.durationText(minutes: summary.focusMinutes)),
                    label: Text("Odak")
                )
            }
            if let best = summary.bestDay {
                line("star.fill", Text("En iyi günün: \(best.formatted(.dateTime.weekday(.wide)))"))
            }
            if let sleep = summary.averageSleepHours {
                line("bed.double.fill", Text("Ortalama uyku: \(HealthMetric.sleepHours.amountText(sleep))"))
            }
            if let steps = summary.averageSteps {
                line("figure.walk", Text("Günlük ortalama: \(HealthMetric.steps.amountText(steps.rounded()))"))
            }
        }
        .padding(.vertical, 4)
        .accessibilityIdentifier("weeklySummary")
    }

    private func tile(value: Text, label: Text) -> some View {
        VStack(spacing: 2) {
            value.font(.title2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            label.font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func line(_ symbol: String, _ text: Text) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(.green).frame(width: 22)
            text
        }
        .font(.subheadline)
    }
}

private struct InsightRow: View {
    let item: InsightMath.Correlation

    private var sentence: Text {
        let amount = item.metric.amountText(item.threshold)
        let met = item.rateMet.formatted(.percent.precision(.fractionLength(0)))
        let other = item.rateOther.formatted(.percent.precision(.fractionLength(0)))
        switch item.metric {
        case .sleepHours:
            return Text("En az \(amount) uyuduğun günlerde alışkanlıklarının \(met) kadarını tamamlıyorsun, diğer günlerde \(other).")
        case .steps:
            return Text("En az \(amount) attığın günlerde alışkanlıklarının \(met) kadarını tamamlıyorsun, diğer günlerde \(other).")
        default:
            return Text("\(item.metric.title) en az \(amount) olan günlerde alışkanlıklarının \(met) kadarını tamamlıyorsun, diğer günlerde \(other).")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            sentence
            Text("\(item.daysMet) gün ile \(item.daysOther) gün karşılaştırıldı.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
