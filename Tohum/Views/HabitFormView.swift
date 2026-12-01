import SwiftUI
import SwiftData
import WidgetKit

/// Hem yeni alışkanlık eklemek hem de var olanı düzenlemek için tek form.
struct HabitFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var habits: [Habit]

    /// nil ise yeni alışkanlık eklenir.
    let habit: Habit?

    @State private var name: String
    @State private var icon: String
    @State private var reminderOn: Bool
    @State private var reminderTime: Date
    @State private var showingDeniedAlert = false

    private let icons = ["leaf", "book", "figure.run", "drop", "bed.double", "fork.knife", "brain.head.profile", "pencil"]

    init(habit: Habit? = nil) {
        self.habit = habit
        _name = State(initialValue: habit?.name ?? "")
        _icon = State(initialValue: habit?.icon ?? "leaf")
        _reminderOn = State(initialValue: habit?.reminderHour != nil)
        var components = DateComponents()
        components.hour = habit?.reminderHour ?? 9
        components.minute = habit?.reminderMinute ?? 0
        _reminderTime = State(initialValue: Calendar.current.date(from: components) ?? Date())
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Alışkanlığın adı", text: $name)
                        // Otomatik düzeltme kısa adları başka kelimelere çeviriyordu.
                        .autocorrectionDisabled()
                    Picker("İkon", selection: $icon) {
                        ForEach(icons, id: \.self) { symbol in
                            Image(systemName: symbol).tag(symbol)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Toggle("Hatırlatıcı", isOn: $reminderOn)
                    if reminderOn {
                        DatePicker("Saat", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    }
                }
            }
            .navigationTitle(habit == nil ? Text("Yeni alışkanlık") : Text("Alışkanlığı düzenle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        habit == nil ? Text("Ekle") : Text("Kaydet")
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
            .alert("Bildirim izni kapalı", isPresented: $showingDeniedAlert) {
                Button("Tamam") { dismiss() }
            } message: {
                Text("Alışkanlık kaydedildi ama hatırlatıcı kurulamadı. Ayarlar'dan Tohum için bildirimleri açabilirsin.")
            }
        }
    }

    private func save() async {
        let target: Habit
        if let habit {
            target = habit
        } else {
            target = Habit(name: trimmedName, icon: icon)
            target.sortOrder = (habits.map(\.sortOrder).max() ?? -1) + 1
            context.insert(target)
        }
        target.name = trimmedName
        target.icon = icon

        var allowed = true
        if reminderOn {
            allowed = await ReminderScheduler.requestAuthorization()
        }
        if reminderOn && allowed {
            let components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
            target.reminderHour = components.hour
            target.reminderMinute = components.minute
        } else {
            target.reminderHour = nil
            target.reminderMinute = nil
        }
        ReminderScheduler.sync(target)
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()

        if reminderOn && !allowed {
            showingDeniedAlert = true
        } else {
            dismiss()
        }
    }
}
