import SwiftUI
import SwiftData

struct JournalView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \JournalEntry.date, order: .reverse) private var entries: [JournalEntry]
    @State private var editingDate: EditingDate?
    @State private var showingAISettings = false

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
                Section {
                    if let todayEntry {
                        Button { editingDate = EditingDate(date: todayEntry.date) } label: {
                            JournalEntryRow(entry: todayEntry, showsDate: false)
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

                if !pastEntries.isEmpty {
                    Section {
                        ForEach(pastEntries) { entry in
                            Button { editingDate = EditingDate(date: entry.date) } label: {
                                JournalEntryRow(entry: entry, showsDate: true)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete(perform: delete)
                    } header: {
                        Text("Önceki günler")
                    }
                }
            }
            .navigationTitle("Günlük")
            .toolbar {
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
        }
    }

    private func delete(at offsets: IndexSet) {
        let targets = offsets.map { pastEntries[$0] }
        targets.forEach(context.delete)
        try? context.save()
    }
}

private struct JournalEntryRow: View {
    let entry: JournalEntry
    let showsDate: Bool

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
