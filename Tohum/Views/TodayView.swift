import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var habits: [Habit]
    @State private var showingAdd = false
    @State private var editing: Habit?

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
                                .swipeActions(edge: .leading) {
                                    Button("Düzenle", systemImage: "pencil") { editing = habit }
                                        .tint(.blue)
                                }
                                .contextMenu {
                                    Button("Düzenle", systemImage: "pencil") { editing = habit }
                                }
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
                HabitFormView()
            }
            .sheet(item: $editing) { habit in
                HabitFormView(habit: habit)
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            ReminderScheduler.cancel(habitID: habits[index].id)
            context.delete(habits[index])
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(for: [Habit.self, HabitLog.self, JournalEntry.self], inMemory: true)
}
