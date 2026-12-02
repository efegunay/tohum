import SwiftUI
import SwiftData

struct JournalView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \JournalEntry.date, order: .reverse) private var entries: [JournalEntry]
    @Query private var attachments: [JournalAttachment]
    @State private var editingDate: EditingDate?
    @State private var showingAISettings = false
    @State private var showingMoodCalendar = false
    @State private var query = ""
    @State private var weeklySummary = WeeklySummaryStore.summary()?.text
    @State private var weeklyError: String?
    @State private var weeklyLoading = false

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var searchResults: [JournalEntry] {
        JournalSearch.filter(entries, query: query)
    }

    /// Gün başına ek sayıları (fotoğraf, ses). Yalnızca tür ve gün okunur, içerik yüklenmez.
    private var attachmentCounts: [Date: (photos: Int, audio: Int)] {
        var result: [Date: (photos: Int, audio: Int)] = [:]
        for attachment in attachments {
            let day = Calendar.current.startOfDay(for: attachment.day)
            var counts = result[day] ?? (photos: 0, audio: 0)
            if attachment.kind == .photo { counts.photos += 1 } else { counts.audio += 1 }
            result[day] = counts
        }
        return result
    }

    private func counts(for entry: JournalEntry) -> (photos: Int, audio: Int) {
        attachmentCounts[Calendar.current.startOfDay(for: entry.date)] ?? (photos: 0, audio: 0)
    }

    private struct EditingDate: Identifiable {
        let date: Date
        var id: Date { date }
    }

    private var todayEntry: JournalEntry? {
        entries.first { Calendar.current.isDateInToday($0.date) }
    }

    private var pastEntries: [JournalEntry] {
        entries.filter { !Calendar.current.isDateInToday($0.date) }
    }

    var body: some View {
        NavigationStack {
            List {
                if isSearching {
                    searchSection
                } else {
                    journalSections
                }
            }
            .searchable(text: $query, prompt: Text("Günlükte ara"))
            .navigationTitle("Günlük")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Ruh hali takvimi", systemImage: "calendar") { showingMoodCalendar = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("AI ayarları", systemImage: "sparkles") { showingAISettings = true }
                }
            }
            .sheet(item: $editingDate) { item in
                JournalEditorView(date: item.date)
            }
            .sheet(isPresented: $showingAISettings) {
                AISettingsView()
            }
            .sheet(isPresented: $showingMoodCalendar) {
                MoodCalendarView()
            }
        }
    }

    @ViewBuilder
    private var searchSection: some View {
        let results = searchResults
        if results.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            Section {
                ForEach(results) { entry in
                    Button { editingDate = EditingDate(date: entry.date) } label: {
                        JournalEntryRow(entry: entry, showsDate: true, attachments: counts(for: entry))
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("\(results.count) sonuç")
            }
        }
    }

    @ViewBuilder
    private var journalSections: some View {
                Section {
                    if let todayEntry {
                        Button { editingDate = EditingDate(date: todayEntry.date) } label: {
                            JournalEntryRow(entry: todayEntry, showsDate: false, attachments: counts(for: todayEntry))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("Düzenle"))
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(verbatim: JournalPrompts.prompt())
                                .font(.headline)
                            Button("Bugünü yaz", systemImage: "square.and.pencil") {
                                editingDate = EditingDate(date: Date())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            // Liste içinde ikon vurgu rengini (mavi) alıyordu; yazıyla aynı renkte olsun.
                            .foregroundStyle(.white)
                        }
                        .padding(.vertical, 6)
                    }
                } header: {
                    Text("Bugün")
                }

                if JournalAI.isEnabled || weeklySummary != nil {
                    weeklySection
                }

                if !pastEntries.isEmpty {
                    Section {
                        ForEach(pastEntries) { entry in
                            Button { editingDate = EditingDate(date: entry.date) } label: {
                                JournalEntryRow(entry: entry, showsDate: true, attachments: counts(for: entry))
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete(perform: delete)
                    } header: {
                        Text("Önceki günler")
                    }
                }
    }

    /// Son yedi günün günlük yazıları ve alışkanlıklarından AI özeti. Yalnızca düğmeye basınca gönderilir.
    private var weeklySection: some View {
        Section {
            if let weeklySummary {
                Text(verbatim: weeklySummary)
                    .accessibilityIdentifier("weeklySummary")
            }
            if let weeklyError {
                Label { Text(verbatim: weeklyError) } icon: {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                .font(.footnote)
            }
            if JournalAI.isEnabled {
                Button {
                    Task { await requestWeeklySummary() }
                } label: {
                    HStack {
                        Label {
                            weeklySummary == nil ? Text("Haftalık özet al") : Text("Özeti yenile")
                        } icon: {
                            Image(systemName: "sparkles")
                        }
                        if weeklyLoading {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(weeklyLoading)
                .accessibilityIdentifier("weeklySummaryButton")
            }
        } header: {
            Text("Haftalık özet")
        } footer: {
            if JournalAI.isEnabled {
                Text("Düğmeye basınca son yedi günün günlük yazıları, ruh halleri ve alışkanlık sayıları seçtiğin AI'a gönderilir. Sağlık verileri gönderilmez.")
            }
        }
    }

    @MainActor
    private func requestWeeklySummary() async {
        weeklyError = nil
        let window = Set(WeeklySummaryPrompt.window())
        let calendar = Calendar.current
        let days = entries
            .filter { window.contains(calendar.startOfDay(for: $0.date)) }
            .map { WeeklySummaryDay(date: $0.date, moodLabel: JournalMood(rawValue: $0.mood)?.label, text: $0.text) }
        let habits = HabitActions.activeHabits(in: context).map {
            WeeklySummaryHabit(name: $0.name, doneDays: $0.completedDays.intersection(window).count, isQuit: $0.kind == .quit)
        }
        guard !days.isEmpty || !habits.isEmpty else {
            weeklyError = String(localized: "Özetlenecek bir şey yok. Önce bir alışkanlık ekle ya da günlüğe yaz.")
            return
        }
        weeklyLoading = true
        defer { weeklyLoading = false }
        do {
            let text = try await JournalAI.commenter().respond(
                instructions: WeeklySummaryPrompt.instructions,
                message: WeeklySummaryPrompt.message(days: days, habits: habits)
            )
            WeeklySummaryStore.save(text)
            weeklySummary = text
        } catch {
            weeklyError = error.localizedDescription
        }
    }

    private func delete(at offsets: IndexSet) {
        let targets = offsets.map { pastEntries[$0] }
        targets.forEach { JournalActions.delete($0, in: context) }
    }
}

private struct JournalEntryRow: View {
    let entry: JournalEntry
    let showsDate: Bool
    var attachments: (photos: Int, audio: Int) = (photos: 0, audio: 0)

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let mood = JournalMood(rawValue: entry.mood) {
                Text(verbatim: mood.emoji)
                    .font(.title2)
                    .accessibilityLabel(Text(verbatim: mood.label))
            }
            VStack(alignment: .leading, spacing: 4) {
                if showsDate {
                    Text(entry.date, format: .dateTime.day().month(.wide).weekday(.wide))
                        .font(.subheadline.weight(.semibold))
                }
                if !entry.text.isEmpty {
                    Text(verbatim: entry.text)
                        .lineLimit(showsDate ? 2 : 6)
                        .foregroundStyle(showsDate ? .secondary : .primary)
                } else if let mood = JournalMood(rawValue: entry.mood) {
                    Text(verbatim: mood.label).foregroundStyle(.secondary)
                }
                if attachments.photos > 0 || attachments.audio > 0 {
                    HStack(spacing: 10) {
                        if attachments.photos > 0 {
                            Label { Text(verbatim: "\(attachments.photos)") } icon: { Image(systemName: "photo") }
                                .accessibilityLabel(Text("\(attachments.photos) fotoğraf"))
                        }
                        if attachments.audio > 0 {
                            Label { Text(verbatim: "\(attachments.audio)") } icon: { Image(systemName: "mic") }
                                .accessibilityLabel(Text("\(attachments.audio) ses notu"))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("journalAttachments")
                }
                if !showsDate, let comment = entry.aiComment, !comment.isEmpty {
                    Label { Text(verbatim: comment) } icon: { Image(systemName: "sparkles") }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }
}

#Preview {
    JournalView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
