import SwiftUI
import SwiftData

/// Bir günün günlük kaydını yazma ve düzenleme ekranı.
struct JournalEditorView: View {
    let date: Date

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mood: JournalMood?
    @State private var text = ""
    @State private var prompt = ""
    @State private var loaded = false
    @FocusState private var textFocused: Bool
    @State private var aiComment: String?
    @State private var aiError: String?
    @State private var aiLoading = false

    private var isEmpty: Bool {
        mood == nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        ForEach(JournalMood.allCases) { option in
                            Button {
                                mood = (mood == option) ? nil : option
                            } label: {
                                Text(verbatim: option.emoji)
                                    .font(.title)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        mood == option ? Color.green.opacity(0.25) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: option.label))
                            .accessibilityAddTraits(mood == option ? .isSelected : [])
                        }
                    }
                } header: {
                    Text("Bugün nasılsın?")
                }

                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        // Klavyenin üstündeki "Bitti" düğmesi alanın sağ alt köşesine biniyor;
                        // son satır onun altında kalmasın diye yazıya alt boşluk bırakılır.
                        .contentMargins(.bottom, 44, for: .scrollContent)
                        .focused($textFocused)
                        .accessibilityIdentifier("journalText")
                        .accessibilityLabel(Text("Günlük yazısı"))
                } header: {
                    Text(verbatim: prompt)
                        .textCase(nil)
                }

                if JournalAI.isEnabled || aiComment != nil {
                    Section {
                        if let aiComment {
                            Text(verbatim: aiComment)
                                .accessibilityIdentifier("aiComment")
                        }
                        if let aiError {
                            Label { Text(verbatim: aiError) } icon: {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                            }
                            .font(.footnote)
                        }
                        if JournalAI.isEnabled {
                            Button {
                                Task { await requestComment() }
                            } label: {
                                HStack {
                                    Label {
                                        aiComment == nil ? Text("AI yorumu al") : Text("Yorumu yenile")
                                    } icon: {
                                        Image(systemName: "sparkles")
                                    }
                                    if aiLoading {
                                        Spacer()
                                        ProgressView()
                                    }
                                }
                            }
                            .disabled(aiLoading || isEmpty)
                        }
                    } header: {
                        Text("AI yorumu")
                    }
                }
            }
            .navigationTitle(Text(date, format: .dateTime.day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        JournalActions.save(date: date, mood: mood, text: text, prompt: prompt, in: context)
                        // Kullanıcı açtıysa ruh hali Sağlık'a da yazılır.
                        let savedMood = mood, day = date
                        Task { await HealthWriter.recordMood(savedMood, day: day) }
                        dismiss()
                    }
                    .disabled(isEmpty && !hadEntry)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Bitti") { textFocused = false }
                }
            }
            .onAppear(perform: load)
        }
    }

    @State private var hadEntry = false

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let entry = JournalActions.entry(for: date, in: context) {
            hadEntry = true
            mood = JournalMood(rawValue: entry.mood)
            text = entry.text
            prompt = entry.prompt.isEmpty ? JournalPrompts.prompt(for: date) : entry.prompt
            aiComment = entry.aiComment
        } else {
            prompt = JournalPrompts.prompt(for: date)
        }
    }
}

extension JournalEditorView {
    /// Yazıyı önce kaydeder, sonra seçili AI'dan yorum ister ve yorumu kayda yazar.
    @MainActor
    fileprivate func requestComment() async {
        textFocused = false
        aiError = nil
        guard let entry = JournalActions.save(date: date, mood: mood, text: text, prompt: prompt, in: context) else { return }
        hadEntry = true
        let habits = Calendar.current.isDateInToday(date) ? HabitActions.activeHabits(in: context) : []
        let input = JournalAIInput(
            text: entry.text,
            moodLabel: mood?.label,
            question: prompt,
            doneHabits: habits.filter { HabitActions.isDone($0) }.map(\.name),
            pendingHabits: habits.filter { !HabitActions.isDone($0) }.map(\.name)
        )
        aiLoading = true
        defer { aiLoading = false }
        do {
            let comment = try await JournalAI.commenter().comment(on: input)
            entry.aiComment = comment
            try? context.save()
            aiComment = comment
        } catch {
            aiError = error.localizedDescription
        }
    }
}

#Preview {
    JournalEditorView(date: Date())
        .modelContainer(try! SharedStore.inMemoryContainer())
}
