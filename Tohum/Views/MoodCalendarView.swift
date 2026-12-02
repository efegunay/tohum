import SwiftUI
import SwiftData

/// Ay ay ruh hali takvimi. Bir güne dokununca o günün kaydı açılır (geçmiş günler de yazılabilir).
struct MoodCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \JournalEntry.date) private var entries: [JournalEntry]
    @State private var month = Date()
    @State private var editing: EditingDay?

    private struct EditingDay: Identifiable {
        let date: Date
        var id: Date { date }
    }

    private var calendar: Calendar { .current }

    private var moods: [Date: JournalMood] {
        MoodCalendar.moods(from: entries.map { (date: $0.date, mood: $0.mood) }, calendar: calendar)
    }

    private var writtenDays: Set<Date> {
        Set(entries.filter { !$0.text.isEmpty }.map { calendar.startOfDay(for: $0.date) })
    }

    private var isCurrentMonth: Bool {
        calendar.isDate(month, equalTo: Date(), toGranularity: .month)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    grid
                    summary
                    NavigationLink {
                        MoodTrendsView(month: month)
                    } label: {
                        Label("Aylık grafik", systemImage: "chart.xyaxis.line")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("moodTrends")
                }
                .padding()
            }
            .navigationTitle("Ruh hali takvimi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .sheet(item: $editing) { day in
                JournalEditorView(date: day.date).journalLockCover()
            }
        }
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
                .accessibilityIdentifier("moodCalendarMonth")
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

    private var grid: some View {
        let moods = moods
        let written = writtenDays
        let today = calendar.startOfDay(for: Date())
        let cells = Array(MoodCalendar.grid(for: month, calendar: calendar).enumerated())
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
            ForEach(Array(MoodCalendar.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { _, symbol in
                Text(verbatim: symbol)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            ForEach(cells, id: \.offset) { _, day in
                if let day {
                    let isFuture = day > today
                    Button {
                        editing = EditingDay(date: day)
                    } label: {
                        VStack(spacing: 2) {
                            Text(verbatim: "\(calendar.component(.day, from: day))")
                                .font(.caption2)
                                .foregroundStyle(day == today ? Color.green : Color.secondary)
                            if let mood = moods[day] {
                                Text(verbatim: mood.emoji).font(.title3)
                            } else {
                                Circle()
                                    .fill(written.contains(day) ? Color.green.opacity(0.5) : Color.secondary.opacity(0.15))
                                    .frame(width: 8, height: 8)
                                    .frame(height: 26)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            day == today ? Color.green.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                    .opacity(isFuture ? 0.35 : 1)
                    .accessibilityLabel(Text(day, format: .dateTime.day().month(.wide)))
                    .accessibilityValue(Text(verbatim: moods[day]?.label ?? ""))
                    .accessibilityIdentifier("moodDay\(calendar.component(.day, from: day))")
                } else {
                    Color.clear.frame(minHeight: 48)
                }
            }
        }
    }

    @ViewBuilder
    private var summary: some View {
        let counts = MoodCalendar.counts(in: month, moods: moods, calendar: calendar)
        if counts.isEmpty {
            Text("Bu ay ruh hali işaretlenmedi. Bir güne dokunup yazabilirsin.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        } else {
            HStack(spacing: 16) {
                ForEach(counts, id: \.mood) { item in
                    VStack(spacing: 2) {
                        Text(verbatim: item.mood.emoji).font(.title2)
                        Text("\(item.count) gün")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(verbatim: item.mood.label))
                    .accessibilityValue(Text("\(item.count) gün"))
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("moodCalendarSummary")
        }
    }

    private func shift(by months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: month) {
            month = next
        }
    }
}

#Preview {
    MoodCalendarView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
