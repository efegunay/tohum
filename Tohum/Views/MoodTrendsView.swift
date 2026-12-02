import SwiftUI
import SwiftData
import Charts

/// Aylık ruh hali grafiği: ruh hali çizgisi ve altında uyku, adım ya da odak süresi.
/// Veriler telefonda karşılaştırılır; hiçbir yere gönderilmez.
struct MoodTrendsView: View {
    @Query(sort: \JournalEntry.date) private var entries: [JournalEntry]
    @Query private var sessions: [FocusSession]
    @State var month: Date
    @State private var companion: MoodCompanion = .sleep
    @State private var health: [MoodCompanion: [Date: Double]] = [:]

    private var calendar: Calendar { .current }

    private var moods: [Date: JournalMood] {
        MoodCalendar.moods(from: entries.map { (date: $0.date, mood: $0.mood) }, calendar: calendar)
    }

    private var companionValues: [Date: Double] {
        if companion == .focus {
            return MoodTrends.focusMinutes(
                sessions: sessions.map { (start: $0.startedAt, minutes: $0.actualMinutes) },
                calendar: calendar
            )
        }
        return health[companion] ?? [:]
    }

    private var monthDomain: ClosedRange<Date> {
        let interval = calendar.dateInterval(of: .month, for: month) ?? DateInterval(start: month, duration: 86_400 * 30)
        return interval.start...interval.end
    }

    private var isCurrentMonth: Bool {
        calendar.isDate(month, equalTo: Date(), toGranularity: .month)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                moodChart
                Picker("Karşılaştır", selection: $companion) {
                    ForEach(MoodCompanion.allCases) { item in
                        Text(verbatim: item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("moodCompanionPicker")
                companionChart
                comparisonText
            }
            .padding()
        }
        .readableWidth()
        .navigationTitle("Aylık grafik")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: month) { await loadHealth() }
    }

    private var header: some View {
        HStack {
            Button {
                shift(by: -1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Önceki ay"))
            Spacer()
            Text(month, format: .dateTime.month(.wide).year())
                .font(.title3.weight(.semibold))
                .accessibilityIdentifier("moodTrendsMonth")
            Spacer()
            Button {
                shift(by: 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(isCurrentMonth)
            .accessibilityLabel(Text("Sonraki ay"))
        }
    }

    @ViewBuilder
    private var moodChart: some View {
        let points = MoodTrends.points(moods: moods, month: month, calendar: calendar)
        VStack(alignment: .leading, spacing: 8) {
            Text("Ruh hali").font(.headline)
            if points.isEmpty {
                Text("Bu ay ruh hali işaretlenmedi. Günlükte ruh halini seçtikçe grafik dolar.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("moodTrendsEmpty")
            } else {
                Chart(points) { point in
                    LineMark(x: .value("Gün", point.day, unit: .day), y: .value("Ruh hali", point.score))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(.green)
                    PointMark(x: .value("Gün", point.day, unit: .day), y: .value("Ruh hali", point.score))
                        .foregroundStyle(.green)
                }
                .chartXScale(domain: monthDomain)
                .chartYScale(domain: 0.5...5.5)
                .chartYAxis {
                    AxisMarks(values: [1, 2, 3, 4, 5]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let score = value.as(Int.self), let mood = MoodTrends.mood(forScore: score) {
                                Text(verbatim: mood.emoji)
                            }
                        }
                    }
                }
                .frame(height: 180)
                .accessibilityIdentifier("moodTrendsChart")
            }
        }
    }

    @ViewBuilder
    private var companionChart: some View {
        let values = MoodTrends.values(companionValues, in: month, calendar: calendar)
        if values.isEmpty {
            Group {
                if companion == .focus {
                    Text("Bu ay odak oturumu yok.")
                } else {
                    Text("Bu ay için Sağlık verisi yok. Sağlık uygulamasında Tohum'a okuma izni verdiysen veriler burada görünür.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("moodCompanionEmpty")
        } else {
            Chart(values) { point in
                BarMark(x: .value("Gün", point.day, unit: .day), y: .value(companion.title, point.value))
                    .foregroundStyle(.blue.opacity(0.7))
            }
            .chartXScale(domain: monthDomain)
            .frame(height: 140)
            .accessibilityIdentifier("moodCompanionChart")
        }
    }

    @ViewBuilder
    private var comparisonText: some View {
        if let result = MoodTrends.comparison(moods: moods, values: companionValues, month: month, calendar: calendar) {
            let good = companion.text(result.goodAverage)
            let low = companion.text(result.lowAverage)
            Text("İyi hissettiğin günlerde ortalama \(good), keyifsiz günlerde \(low).")
                .font(.subheadline)
                .accessibilityIdentifier("moodComparison")
            Text("Bu bir ilişki gösterir, neden göstermez. Hesap telefonunda yapılır.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("Karşılaştırma için hem iyi hem keyifsiz en az ikişer gün gerekir.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func shift(by months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: month) {
            month = next
        }
    }

    private func loadHealth() async {
        let now = Date()
        let days = MoodTrends.daysBack(toCover: month, now: now, calendar: calendar)
        guard days > 0 else { return }
        // Gerçek cihazda izin ekranı ilk açılışta bir kez çıkar; testlerde hiç çıkmaz.
        if HealthWriter.isAvailable {
            _ = await HealthSync.reader.requestAccess(to: [.sleepHours, .steps])
        }
        for item in MoodCompanion.allCases {
            guard let metric = item.metric else { continue }
            health[item] = await HealthInsights.reader.dailyValues(for: metric, days: days, now: now)
        }
    }
}

#Preview {
    NavigationStack { MoodTrendsView(month: Date()) }
        .modelContainer(try! SharedStore.inMemoryContainer())
}
