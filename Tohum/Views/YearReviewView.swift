import SwiftUI
import SwiftData
import Charts

/// Yıl özeti: yıl boyunca ne kadar yapıldı, en iyi seri, en çok yapılan alışkanlık, odak ve günlük.
struct YearReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var habits: [Habit]
    @Query private var sessions: [FocusSession]
    @Query private var entries: [JournalEntry]
    @State private var year = Calendar.current.component(.year, from: Date())

    private var years: [Int] {
        let dates = habits.flatMap { $0.completedDays } + sessions.map(\.startedAt) + entries.map(\.date)
        return YearReview.years(dates: dates)
    }

    private var review: YearReview {
        YearReview.make(
            year: year,
            habits: habits.map {
                YearReviewHabit(name: $0.name, icon: $0.icon, completedDays: $0.completedDays,
                                skippedDays: $0.skippedDays, schedule: $0.schedule)
            },
            focus: sessions.map { (date: $0.startedAt, minutes: $0.actualMinutes) },
            journal: entries.map { (date: $0.date, mood: $0.mood) }
        )
    }

    var body: some View {
        let review = review
        let years = years
        NavigationStack {
            List {
                if years.count > 1 {
                    Picker("Yıl", selection: $year) {
                        ForEach(years, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    }
                }
                if review.isEmpty {
                    ContentUnavailableView(
                        "Bu yıl için henüz veri yok",
                        systemImage: "sparkles",
                        description: Text("Alışkanlıklarını işaretledikçe yıl özetin burada birikir.")
                    )
                } else {
                    Section {
                        tile("checkmark.circle.fill", value: "\(review.totalCompletions)", label: Text("toplam işaret"))
                        tile("calendar", value: "\(review.activeDays)", label: Text("gün en az bir alışkanlık yapıldı"))
                        if review.bestStreak > 0 {
                            tile("flame.fill", value: "\(review.bestStreak)",
                                 label: Text("günlük en uzun seri (\(review.bestStreakHabit ?? ""))"))
                        }
                        if let habit = review.topHabit {
                            tile(review.topHabitIcon ?? "star.fill", value: "\(review.topHabitDays)",
                                 label: Text("gün ile en çok yapılan: \(habit)"))
                        }
                    } header: {
                        Text("Alışkanlıklar")
                    }
                    .accessibilityIdentifier("yearHabits")

                    if review.totalCompletions > 0 {
                        Section {
                            Chart(Array(review.monthly.enumerated()), id: \.offset) { index, count in
                                // Eksen değeri ayın sırasıdır: tek harfli ay adları (M, A, E, H, T) birbirine
                                // karışıp on iki ayı dokuz sütuna indiriyordu. Harf yalnızca etikette kullanılır.
                                BarMark(
                                    x: .value("Ay", String(index)),
                                    y: .value("İşaret", count)
                                )
                                .foregroundStyle(index + 1 == review.bestMonth ? Color.green : Color.green.opacity(0.45))
                            }
                            .chartXAxis {
                                AxisMarks { value in
                                    AxisValueLabel {
                                        if let key = value.as(String.self), let index = Int(key),
                                           Calendar.current.veryShortStandaloneMonthSymbols.indices.contains(index) {
                                            Text(verbatim: Calendar.current.veryShortStandaloneMonthSymbols[index])
                                        }
                                    }
                                }
                            }
                            .frame(height: 140)
                            .accessibilityLabel(Text("Aylara göre işaretler"))
                            if let month = review.bestMonth {
                                Text("En dolu ayın \(Calendar.current.standaloneMonthSymbols[month - 1]).")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        } header: {
                            Text("Aylar")
                        }
                    }

                    if review.focusMinutes > 0 || review.journalEntries > 0 {
                        Section {
                            if review.focusMinutes > 0 {
                                tile("timer", value: FocusSummary.durationText(minutes: review.focusMinutes), label: Text("odak"))
                            }
                            if review.journalEntries > 0 {
                                tile("book.fill", value: "\(review.journalEntries)", label: Text("gün günlük yazıldı"))
                            }
                            if let mood = review.topMood {
                                HStack(spacing: 12) {
                                    Text(verbatim: mood.emoji).font(.title2).frame(width: 32)
                                    Text("En sık ruh halin: \(mood.label)")
                                }
                            }
                        } header: {
                            Text("Odak ve günlük")
                        }
                    }

                    Section {
                        ShareLink(
                            item: ShareCard { ShareCard.image(of: YearCardView(review: review)) },
                            preview: SharePreview(Text(verbatim: "Tohum \(review.year)"))
                        ) {
                            Label("Özet kartını paylaş", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("yearShare")
                    } footer: {
                        Text("Kart yalnızca sen paylaşırsan telefonundan çıkar.")
                    }
                }
            }
            .navigationTitle(Text(verbatim: "\(year)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
        }
    }

    private func tile(_ symbol: String, value: String, label: Text) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.green)
                .frame(width: 32)
            Text(verbatim: value)
                .font(.title2.weight(.semibold).monospacedDigit())
            label
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    YearReviewView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
