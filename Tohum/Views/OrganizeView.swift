import SwiftUI
import SwiftData
import WidgetKit

/// Alışkanlıkları sürükleyerek sıralama ve arşiv. Arşivlenen alışkanlığın kayıtları silinmez.
struct OrganizeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var active: [Habit]
    @Query(filter: #Predicate<Habit> { $0.isArchived }, sort: \Habit.name)
    private var archived: [Habit]
    @State private var deleting: Habit?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(active) { habit in
                        row(habit)
                            .swipeActions(edge: .trailing) {
                                Button("Arşivle", systemImage: "archivebox") { setArchived(habit, true) }
                                    .tint(.indigo)
                            }
                            .contextMenu {
                                Button("Arşivle", systemImage: "archivebox") { setArchived(habit, true) }
                            }
                            .accessibilityIdentifier("organize-\(habit.name)")
                    }
                    .onMove(perform: move)
                } header: {
                    Text("Alışkanlıklar")
                } footer: {
                    Text("Sıralamak için basılı tutup sürükle. Arşivlemek için sola kaydır; arşivdeki alışkanlık listede görünmez ama kayıtları durur.")
                }

                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { habit in
                            row(habit)
                                .swipeActions(edge: .trailing) {
                                    Button("Sil", systemImage: "trash", role: .destructive) { deleting = habit }
                                    Button("Geri getir", systemImage: "arrow.uturn.backward") { setArchived(habit, false) }
                                        .tint(.green)
                                }
                                .contextMenu {
                                    Button("Geri getir", systemImage: "arrow.uturn.backward") { setArchived(habit, false) }
                                }
                        }
                    } header: {
                        Text("Arşiv")
                    }
                }
            }
            .navigationTitle("Sırala ve arşivle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .confirmationDialog(
                "Alışkanlık silinsin mi?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible,
                presenting: deleting
            ) { habit in
                Button("Sil", role: .destructive) {
                    ReminderScheduler.cancel(habitID: habit.id)
                    context.delete(habit)
                    try? context.save()
                    ReminderScheduler.resync(in: context)
                    WidgetCenter.shared.reloadAllTimelines()
                }
                Button("Vazgeç", role: .cancel) {}
            } message: { habit in
                Text("\(habit.name) ve bütün kayıtları kalıcı olarak silinir.")
            }
        }
    }

    private func row(_ habit: Habit) -> some View {
        Label {
            Text(verbatim: habit.name)
        } icon: {
            Image(systemName: habit.icon).foregroundStyle(habit.color)
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = active
        ordered.move(fromOffsets: source, toOffset: destination)
        HabitActions.reorder(ordered, in: context)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func setArchived(_ habit: Habit, _ value: Bool) {
        HabitActions.setArchived(habit, value, in: context)
        if value {
            ReminderScheduler.cancel(habitID: habit.id)
            ReminderScheduler.resync(in: context)
        } else {
            ReminderScheduler.sync(habit)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

#Preview {
    OrganizeView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
