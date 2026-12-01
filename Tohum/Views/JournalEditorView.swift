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
                        .focused($textFocused)
                        .accessibilityIdentifier("journalText")
                        .accessibilityLabel(Text("Günlük yazısı"))
                } header: {
                    Text(verbatim: prompt)
                        .textCase(nil)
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
        } else {
            prompt = JournalPrompts.prompt(for: date)
        }
    }
}

#Preview {
    JournalEditorView(date: Date())
        .modelContainer(try! SharedStore.inMemoryContainer())
}
