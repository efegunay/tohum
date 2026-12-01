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
    /// Bağlı Sağlık verisi; boş metin "yok" demek.
    @State private var metricRaw: String
    @State private var targetText: String
    /// Yatış saati hedefi (yalnızca saat ve dakikası kullanılır).
    @State private var bedtimeTarget: Date
    @AppStorage(HealthGoalNotifier.defaultsKey) private var goalNotifications = false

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
        let metric = HealthMetric(typeIdentifier: habit?.healthKitTypeIdentifier)
        _metricRaw = State(initialValue: metric?.rawValue ?? "")
        _targetText = State(initialValue: metric == nil || metric?.targetIsClockTime == true ? "" : Self.targetString(habit?.targetValue ?? 0))
        let bedtimeValue = metric == .bedtime ? (habit?.targetValue ?? HealthMetric.bedtime.defaultTarget) : HealthMetric.bedtime.defaultTarget
        let clock = HealthMetric.clock(fromBedtimeValue: bedtimeValue)
        _bedtimeTarget = State(initialValue: Calendar.current.date(from: DateComponents(hour: clock.hour, minute: clock.minute)) ?? Date())
    }

    private var metric: HealthMetric? { HealthMetric(rawValue: metricRaw) }

    private static func targetString(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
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
                if HealthSync.reader.isAvailable {
                    Section {
                        Picker("Sağlık verisi", selection: $metricRaw) {
                            Text("Yok").tag("")
                            ForEach(HealthMetric.allCases) { option in
                                Text(verbatim: option.title).tag(option.rawValue)
                            }
                        }
                        if let metric, metric.targetIsClockTime {
                            DatePicker("En geç yatış saati", selection: $bedtimeTarget, displayedComponents: .hourAndMinute)
                                .accessibilityIdentifier("healthBedtimeTarget")
                        } else if let metric {
                            HStack {
                                Text("Günlük hedef")
                                Spacer()
                                TextField(Self.targetString(metric.defaultTarget), text: $targetText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 120)
                                    .accessibilityIdentifier("healthTarget")
                                Text(verbatim: metric.unitLabel).foregroundStyle(.secondary)
                            }
                        }
                        if metric != nil {
                            Toggle("Hedefe ulaşınca bildir", isOn: $goalNotifications)
                                .accessibilityIdentifier("healthGoalNotifications")
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Bir Sağlık verisi seçersen, bugünkü değer hedefe ulaşınca alışkanlık uygulamayı açmasan da kendiliğinden işaretlenir. Bildirim ayarı Sağlık verisine bağlı bütün alışkanlıklar için geçerlidir. Tohum Sağlık verilerini yalnızca okur ve telefonundan dışarı göndermez.")
                            if metric == .sleepHours || metric == .bedtime {
                                Text("Uyku verisi için Sağlık uygulamasında uyku programının açık olması gerekir. Apple Watch yoksa süre, yatakta geçen zamana göre hesaplanır.")
                            } else if metric == .workoutCount || metric == .workoutMinutes {
                                Text("Fitness uygulamasında ya da başka bir uygulamada kaydedip Sağlık'a yazılan antrenmanlar sayılır.")
                            }
                        }
                    }
                    .onChange(of: metricRaw) { _, _ in targetText = "" }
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
        if let metric {
            target.healthKitTypeIdentifier = metric.typeIdentifier
            if metric.targetIsClockTime {
                target.targetValue = HealthMetric.bedtimeValue(for: bedtimeTarget)
            } else {
                target.targetValue = HealthMetric.parseTarget(targetText) ?? metric.defaultTarget
            }
        } else if target.healthKitTypeIdentifier != nil {
            target.healthKitTypeIdentifier = nil
            target.targetValue = 1
        }
        ReminderScheduler.sync(target)
        try? context.save()
        if let metric {
            _ = await HealthSync.reader.requestAccess(to: [metric])
            await HealthSync.syncToday(in: context)
            if goalNotifications, !(await ReminderScheduler.requestAuthorization()) {
                // Bildirim izni yoksa ayar açık görünmesin.
                goalNotifications = false
            }
        }
        HealthBackground.shared.refresh()
        WidgetCenter.shared.reloadAllTimelines()

        if reminderOn && !allowed {
            showingDeniedAlert = true
        } else {
            dismiss()
        }
    }
}
