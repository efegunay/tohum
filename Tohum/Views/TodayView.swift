import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var habits: [Habit]
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            Group {
                if habits.isEmpty {
                    ContentUnavailableView(
                        "Henüz alışkanlık yok",
                        systemImage: "leaf",
                        description: Text("İlk alışkanlığını eklemek için + düğmesine dokun.")
                    )
                } else {
                    List {
                        ForEach(habits) { habit in
                            HabitRow(habit: habit)
                        }
                        .onDelete(perform: delete)
                    }
                }
            }
            .navigationTitle("Bugün")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Alışkanlık ekle", systemImage: "plus") { showingAdd = true }
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddHabitView()
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            context.delete(habits[index])
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(for: [Habit.self, HabitLog.self, JournalEntry.self], inMemory: true)
}
