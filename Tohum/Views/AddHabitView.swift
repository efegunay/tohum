import SwiftUI
import SwiftData

struct AddHabitView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var habits: [Habit]
    @State private var name = ""
    @State private var icon = "leaf"

    private let icons = ["leaf", "book", "figure.run", "drop", "bed.double", "fork.knife", "brain.head.profile", "pencil"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("Alışkanlığın adı", text: $name)
                Picker("İkon", selection: $icon) {
                    ForEach(icons, id: \.self) { symbol in
                        Image(systemName: symbol).tag(symbol)
                    }
                }
                .pickerStyle(.segmented)
            }
            .navigationTitle("Yeni alışkanlık")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ekle", action: add)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func add() {
        let habit = Habit(name: name.trimmingCharacters(in: .whitespaces), icon: icon)
        habit.sortOrder = (habits.map(\.sortOrder).max() ?? -1) + 1
        context.insert(habit)
        dismiss()
    }
}
