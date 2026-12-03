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
    /// Sıklık: "daily" her gün, "days" belirli günler, "weekly" haftada N kez.
    @State private var frequencyMode: String
    @State private var weekdays: Set<Int>
    @State private var timesPerWeek: Int
    @State private var kind: HabitKind
    /// Sayılan alışkanlığın günlük hedefi ve birimi.
    @State private var countTargetText: String
    @State private var unit: String
    /// Günün bölümü; boş metin "fark etmez" demek.
    @State private var dayPartRaw: String
    /// Bağlı Sağlık verisi; boş metin "yok" demek.
    @State private var metricRaw: String
    @State private var targetText: String
    /// Su alışkanlığı: damla düğmesiyle eklenen su ilerletir, hedef litre.
    @State private var isWater: Bool
    @State private var waterTargetText: String
    /// Antrenman alışkanlığının türü (0: her tür) ve saat aralığı.
    @State private var workoutTypeRaw: Int
    @State private var windowOn: Bool
    @State private var windowStart: Date
    @State private var windowEnd: Date
    /// Yatış saati hedefi (yalnızca saat ve dakikası kullanılır).
    @State private var bedtimeTarget: Date
    @AppStorage(HealthGoalNotifier.defaultsKey) private var goalNotifications = false

    @State private var colorRaw: String
    /// Süreli hedef: "goalDays günde goalTarget kez".
    @State private var goalOn: Bool
    @State private var goalTarget: Int
    @State private var goalDays: Int
    @State private var restartGoal = false
    /// AI'dan istenen alışkanlık önerileri (yalnızca düğmeye basınca).
    @State private var suggestions: [String] = []
    @State private var suggestionsLoading = false
    @State private var suggestionsError: String?

    /// Açılıştaki değerler; değişiklik varsa sayfa uyarısız kapanmaz.
    @State private var initialSignature: String?
    @State private var confirmingDiscard = false

    private var signature: String {
        [name, icon, "\(reminderOn)", "\(reminderTime)", frequencyMode, "\(weekdays.sorted())", "\(timesPerWeek)",
         kind.rawValue, countTargetText, unit, dayPartRaw, metricRaw, targetText, "\(isWater)", waterTargetText, "\(workoutTypeRaw)",
         "\(windowOn)", "\(windowStart)", "\(windowEnd)", "\(bedtimeTarget)", colorRaw,
         "\(goalOn)", "\(goalTarget)", "\(goalDays)", "\(restartGoal)"].joined(separator: "|")
    }

    private var hasChanges: Bool {
        guard let initialSignature else { return false }
        return signature != initialSignature
    }

    private let icons = HabitIcons.all
    private let goalDayOptions = [7, 14, 21, 30, 60, 90]

    init(habit: Habit? = nil) {
        self.habit = habit
        _name = State(initialValue: habit?.name ?? "")
        _icon = State(initialValue: habit?.icon ?? "leaf")
        _reminderOn = State(initialValue: habit?.reminderHour != nil)
        _colorRaw = State(initialValue: HabitColor(rawValue: habit?.colorName ?? "")?.rawValue ?? HabitColor.green.rawValue)
        let hasGoal = (habit?.goalTarget ?? 0) > 0 && (habit?.goalDays ?? 0) > 0
        _goalOn = State(initialValue: hasGoal)
        _goalTarget = State(initialValue: hasGoal ? habit?.goalTarget ?? 20 : 20)
        _goalDays = State(initialValue: hasGoal ? habit?.goalDays ?? 30 : 30)
        let kind = habit?.kind ?? .check
        _kind = State(initialValue: kind)
        _countTargetText = State(initialValue: kind == .count ? Self.targetString(habit?.targetValue ?? 8) : "")
        _unit = State(initialValue: habit?.unit ?? "")
        _dayPartRaw = State(initialValue: habit?.dayPartRaw ?? "")
        var components = DateComponents()
        components.hour = habit?.reminderHour ?? 9
        components.minute = habit?.reminderMinute ?? 0
        _reminderTime = State(initialValue: Calendar.current.date(from: components) ?? Date())
        switch habit?.schedule ?? .everyDay {
        case .weekly(let times):
            _frequencyMode = State(initialValue: "weekly")
            _weekdays = State(initialValue: [])
            _timesPerWeek = State(initialValue: times)
        case .days(let days):
            _frequencyMode = State(initialValue: days.isEmpty ? "daily" : "days")
            _weekdays = State(initialValue: days)
            _timesPerWeek = State(initialValue: 3)
        }
        _workoutTypeRaw = State(initialValue: habit?.workoutTypeRaw ?? 0)
        let hasWindow = (habit?.windowStartMinute ?? -1) >= 0 && (habit?.windowEndMinute ?? -1) >= 0
        _windowOn = State(initialValue: hasWindow)
        _windowStart = State(initialValue: Self.date(fromMinute: hasWindow ? habit?.windowStartMinute ?? 300 : 300))
        _windowEnd = State(initialValue: Self.date(fromMinute: hasWindow ? habit?.windowEndMinute ?? 660 : 660))
        let stored = HealthMetric(typeIdentifier: habit?.healthKitTypeIdentifier)
        let water = stored == .water
        _isWater = State(initialValue: water)
        _waterTargetText = State(initialValue: water ? Self.targetString(habit?.targetValue ?? 2) : "")
        let metric = water ? nil : stored
        _metricRaw = State(initialValue: metric?.rawValue ?? "")
        _targetText = State(initialValue: metric == nil || metric?.targetIsClockTime == true ? "" : Self.targetString(habit?.targetValue ?? 0))
        let bedtimeValue = metric == .bedtime ? (habit?.targetValue ?? HealthMetric.bedtime.defaultTarget) : HealthMetric.bedtime.defaultTarget
        let clock = HealthMetric.clock(fromBedtimeValue: bedtimeValue)
        _bedtimeTarget = State(initialValue: Calendar.current.date(from: DateComponents(hour: clock.hour, minute: clock.minute)) ?? Date())
    }

    /// Sağlık verisi yalnızca işaretlenen alışkanlıklara bağlanır.
    private var metric: HealthMetric? {
        if isWater { return .water }
        guard kind == .check, let chosen = HealthMetric(rawValue: metricRaw), chosen != .water else { return nil }
        return chosen
    }

    /// Tür seçicisi: su, işaretlenen bir alışkanlığın özel hâlidir.
    private var kindChoice: Binding<String> {
        Binding {
            isWater ? "water" : kind.rawValue
        } set: { value in
            if value == "water" {
                kind = .check
                isWater = true
                metricRaw = ""
                if waterTargetText.isEmpty { waterTargetText = Self.targetString(HealthMetric.water.defaultTarget) }
            } else {
                isWater = false
                kind = HabitKind(rawValue: value) ?? .check
            }
        }
    }

    /// Sağlık seçeneği (Adım, Hareket, Antrenman, Uyku); seçilince ilk ölçüsü gelir.
    private var healthChoice: Binding<String> {
        Binding {
            guard let chosen = HealthMetric(rawValue: metricRaw) else { return "" }
            return HealthChoice(metric: chosen)?.rawValue ?? chosen.rawValue
        } set: { value in
            if let choice = HealthChoice(rawValue: value) {
                metricRaw = choice.metrics[0].rawValue
            } else {
                metricRaw = value
            }
        }
    }

    /// Alışkanlığın elle işaretlendiği olağan saat (yeterli kayıt varsa).
    private var usualMinute: Int? {
        guard let habit else { return nil }
        let dates = (habit.logs ?? [])
            .filter { $0.isCompletion && $0.sourceRaw != LogSource.healthKit.rawValue }
            .map(\.createdAt)
        return ReminderSuggestion.usualMinute(dates: dates)
    }

    private var selectedColor: Color { (HabitColor(rawValue: colorRaw) ?? .green).color }

    private var isWorkoutMetric: Bool { metric == .workoutCount || metric == .workoutMinutes }

    private static func date(fromMinute minute: Int) -> Date {
        Calendar.current.date(from: DateComponents(hour: minute / 60, minute: minute % 60)) ?? Date()
    }

    private static func minute(from date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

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
                }
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(icons, id: \.self) { symbol in
                                Button {
                                    icon = symbol
                                } label: {
                                    Image(systemName: symbol)
                                        .font(.body)
                                        .frame(width: 40, height: 40)
                                        .foregroundStyle(icon == symbol ? Color.white : selectedColor)
                                        .background(icon == symbol ? selectedColor : selectedColor.opacity(0.12), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Simge"))
                                .accessibilityValue(Text(verbatim: symbol))
                                .accessibilityAddTraits(icon == symbol ? .isSelected : [])
                                .accessibilityIdentifier("icon-\(symbol)")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(HabitColor.allCases) { option in
                                Button {
                                    colorRaw = option.rawValue
                                } label: {
                                    Circle()
                                        .fill(option.color)
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            if colorRaw == option.rawValue {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                        .padding(3)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: option.label))
                                .accessibilityAddTraits(colorRaw == option.rawValue ? .isSelected : [])
                                .accessibilityIdentifier("color-\(option.rawValue)")
                            }
                        }
                    }
                } header: {
                    Text("Simge ve renk")
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 0))
                if habit == nil && trimmedName.isEmpty {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(HabitTemplate.all) { template in
                                    Button {
                                        apply(template)
                                    } label: {
                                        Label {
                                            Text(verbatim: template.name)
                                        } icon: {
                                            Image(systemName: template.icon)
                                        }
                                        .font(.subheadline)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.green.opacity(0.15), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("template-\(template.id)")
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 0))
                    } header: {
                        Text("Şablondan başla")
                    }
                    if JournalAI.isEnabled {
                        suggestionSection
                    }
                }
                Section {
                    Picker("Tür", selection: kindChoice) {
                        Text("İşaretle").tag(HabitKind.check.rawValue)
                        Text("Say").tag(HabitKind.count.rawValue)
                        Text("Su").tag("water")
                        Text("Bırak").tag(HabitKind.quit.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("kindPicker")
                    if kind == .count {
                        HStack {
                            Text("Günlük hedef")
                            Spacer()
                            TextField("8", text: $countTargetText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 80)
                                .accessibilityIdentifier("countTarget")
                        }
                        TextField("Birim (ör. bardak)", text: $unit)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .accessibilityIdentifier("countUnit")
                    }
                    if isWater {
                        HStack {
                            Text("Günlük hedef")
                            Spacer()
                            TextField("2", text: $waterTargetText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 80)
                                .accessibilityIdentifier("waterTarget")
                            Text(verbatim: "L").foregroundStyle(.secondary)
                        }
                    }
                    Picker("Günün bölümü", selection: $dayPartRaw) {
                        Text("Fark etmez").tag("")
                        ForEach(DayPart.allCases) { part in
                            Text(verbatim: part.title).tag(part.rawValue)
                        }
                    }
                    .accessibilityIdentifier("dayPartPicker")
                } header: {
                    Text("Tür")
                } footer: {
                    switch kind {
                    case .check where isWater:
                        Text("Bugün ekranındaki damla düğmesiyle, su widget'ıyla ya da Kontrol Merkezi'nden eklediğin her bardak ilerletir; hedefe ulaşınca gün kendiliğinden işaretlenir. Başka bir uygulamadan Sağlık'a giren su da sayılır, aynı su iki kez sayılmaz.")
                    case .check:
                        Text("Günde bir kez işaretlenir.")
                    case .count:
                        Text("Her dokunuş bir artırır; hedefe ulaşınca gün tamamlanır.")
                    case .quit:
                        Text("Bıraktığın bir şey için. Her gün kendiliğinden tutar ve kaç gündür sürdüğünü gösterir; kaçamak olursa sayaç yeniden başlar.")
                    }
                }
                Section {
                    Toggle("Hatırlatıcı", isOn: $reminderOn)
                    if reminderOn {
                        DatePicker("Saat", selection: $reminderTime, displayedComponents: .hourAndMinute)
                        if let usual = usualMinute, usual != Self.minute(from: reminderTime) {
                            Button {
                                reminderTime = Self.date(fromMinute: usual)
                            } label: {
                                Label {
                                    Text("Genelde \(ReminderSuggestion.text(minute: usual)) civarında işaretliyorsun. Bu saati kullan")
                                } icon: {
                                    Image(systemName: "wand.and.stars")
                                }
                                .font(.footnote)
                            }
                            .accessibilityIdentifier("reminderSuggestion")
                        }
                    }
                }
                if kind != .quit {
                    Section {
                        Picker("Sıklık", selection: $frequencyMode) {
                            Text("Her gün").tag("daily")
                            Text("Belirli günler").tag("days")
                            Text("Haftalık hedef").tag("weekly")
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("frequencyPicker")
                        if frequencyMode == "days" {
                            WeekdayPicker(selection: $weekdays)
                        } else if frequencyMode == "weekly" {
                            Stepper(value: $timesPerWeek, in: 1...6) {
                                Text("Haftada \(timesPerWeek) kez")
                            }
                            .accessibilityIdentifier("timesPerWeek")
                        }
                    } header: {
                        Text("Sıklık")
                    } footer: {
                        if frequencyMode == "days" {
                            Text("Seçmediğin günler serini bozmaz.")
                        } else if frequencyMode == "weekly" {
                            Text("Hangi gün yaptığın fark etmez. Seri, hedefi tutturduğun haftalarla sayılır.")
                        }
                    }
                }
                Section {
                    Toggle("Süreli hedef", isOn: $goalOn)
                        .accessibilityIdentifier("goalToggle")
                    if goalOn {
                        Picker("Süre", selection: $goalDays) {
                            ForEach(goalDayOptions, id: \.self) { days in
                                Text("\(days) gün").tag(days)
                            }
                        }
                        .accessibilityIdentifier("goalDays")
                        Stepper(value: $goalTarget, in: 1...max(1, goalDays)) {
                            Text("\(goalTarget) kez")
                        }
                        .accessibilityIdentifier("goalTarget")
                        if let current = habit?.goal, current.state != .active, !restartGoal {
                            Button("Hedefi yeniden başlat") { restartGoal = true }
                                .accessibilityIdentifier("goalRestart")
                        }
                    }
                } header: {
                    Text("Hedef")
                } footer: {
                    if goalOn {
                        Text("\(goalDays) gün içinde \(goalTarget) kez yapınca hedef tamamlanır ve bir rozet kazanırsın. Hedef kaydettiğin gün başlar.")
                    }
                }
                .onChange(of: goalDays) { _, days in
                    goalTarget = min(goalTarget, days)
                }
                if HealthSync.reader.isAvailable, kind == .check, !isWater {
                    Section {
                        Picker("Sağlık verisi", selection: healthChoice) {
                            Text("Yok").tag("")
                            ForEach(HealthChoice.allCases) { option in
                                Text(verbatim: option.title).tag(option.rawValue)
                            }
                            // Eski sürümde seçilmiş, artık sunulmayan veri (aktif enerji) görünür kalsın.
                            if let legacy = HealthMetric(rawValue: metricRaw), HealthChoice(metric: legacy) == nil {
                                Text(verbatim: legacy.title).tag(legacy.rawValue)
                            }
                        }
                        .accessibilityIdentifier("healthChoice")
                        if let metric, let choice = HealthChoice(metric: metric), choice.metrics.count > 1 {
                            Picker("Ölçü", selection: $metricRaw) {
                                ForEach(choice.metrics) { option in
                                    Text(verbatim: HealthChoice.variantTitle(option)).tag(option.rawValue)
                                }
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("healthVariant")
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
                        if isWorkoutMetric {
                            Picker("Antrenman türü", selection: $workoutTypeRaw) {
                                Text("Hepsi").tag(0)
                                ForEach(WorkoutKind.allCases) { option in
                                    Label(option.title, systemImage: option.symbol).tag(Int(option.rawValue))
                                }
                            }
                            .accessibilityIdentifier("workoutTypePicker")
                            Toggle("Yalnızca belirli saatlerde", isOn: $windowOn)
                                .accessibilityIdentifier("workoutWindowToggle")
                            if windowOn {
                                DatePicker("En erken", selection: $windowStart, displayedComponents: .hourAndMinute)
                                DatePicker("En geç", selection: $windowEnd, displayedComponents: .hourAndMinute)
                            }
                        }
                        if metric != nil {
                            Toggle("Hedefe ulaşınca bildir", isOn: $goalNotifications)
                                .accessibilityIdentifier("healthGoalNotifications")
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Bir Sağlık verisi seçersen, bugünkü değer hedefe ulaşınca alışkanlık uygulamayı açmasan da kendiliğinden işaretlenir. Bildirim ayarı Sağlık verisine bağlı bütün alışkanlıklar için geçerlidir. Tohum Sağlık verilerini telefonundan dışarı göndermez.")
                            if metric == .sleepHours || metric == .bedtime {
                                Text("Uyku verisi için Sağlık uygulamasında uyku programının açık olması gerekir. Apple Watch yoksa süre, yatakta geçen zamana göre hesaplanır.")
                            } else if metric == .workoutCount || metric == .workoutMinutes {
                                Text("Fitness uygulamasında, başka bir uygulamada ya da Tohum'da bu alışkanlığa uzun basıp başlattığın antrenmanlar sayılır. Saat aralığı seçersen yalnızca o aralıkta başlayanlar sayılır.")
                            }
                        }
                    }
                    .onChange(of: metricRaw) { _, _ in targetText = "" }
                }
            }
            .keyboardDismissable()
            .interactiveDismissDisabled(hasChanges)
            .onAppear { if initialSignature == nil { initialSignature = signature } }
            .navigationTitle(habit == nil ? Text("Yeni alışkanlık") : Text("Alışkanlığı düzenle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") {
                        if hasChanges { confirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Değişiklikler kaydedilmesin mi?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Değişiklikleri sil", role: .destructive) { dismiss() }
                        Button("Düzenlemeye devam et", role: .cancel) {}
                    }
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

    /// Şablon formu doldurur; kullanıcı kaydetmeden önce her şeyi değiştirebilir.
    private var suggestionSection: some View {
        Section {
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(suggestions.enumerated()), id: \.offset) { index, suggestion in
                            Button {
                                name = suggestion
                            } label: {
                                Text(verbatim: suggestion)
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.purple.opacity(0.15), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("aiSuggestion-\(index)")
                        }
                    }
                }
            }
            if let suggestionsError {
                Label { Text(verbatim: suggestionsError) } icon: {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                .font(.footnote)
            }
            Button {
                Task { await requestSuggestions() }
            } label: {
                HStack {
                    Label {
                        suggestions.isEmpty ? Text("AI'dan öneri al") : Text("Yeni öneriler al")
                    } icon: {
                        Image(systemName: "sparkles")
                    }
                    if suggestionsLoading {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(suggestionsLoading)
            .accessibilityIdentifier("aiSuggest")
        } footer: {
            Text("Dokununca yalnızca alışkanlıklarının adları seçtiğin AI'a gönderilir. Günlüğün ve Sağlık verilerin gönderilmez.")
        }
    }

    @MainActor
    private func requestSuggestions() async {
        suggestionsError = nil
        suggestionsLoading = true
        defer { suggestionsLoading = false }
        let existing = habits.filter { !$0.isArchived }.map(\.name)
        do {
            let response = try await JournalAI.commenter().respond(
                instructions: HabitSuggestionPrompt.instructions,
                message: HabitSuggestionPrompt.message(existing: existing)
            )
            let parsed = HabitSuggestionPrompt.parse(response, existing: existing)
            if parsed.isEmpty {
                suggestionsError = String(localized: "Modelden öneri gelmedi. Yeniden dene.")
            } else {
                suggestions = parsed
            }
        } catch {
            suggestionsError = error.localizedDescription
        }
    }

    private func apply(_ template: HabitTemplate) {
        name = template.name
        if icons.contains(template.icon) { icon = template.icon }
        kind = template.kind
        isWater = template.isWater
        waterTargetText = template.isWater ? Self.targetString(template.countTarget) : ""
        countTargetText = template.kind == .count ? Self.targetString(template.countTarget) : ""
        unit = template.unit
        dayPartRaw = template.dayPart?.rawValue ?? ""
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
        target.colorName = colorRaw
        if goalOn {
            let changed = target.goalTarget != goalTarget || target.goalDays != goalDays || target.goalStartedAt == nil
            if changed || restartGoal { target.startGoal(target: goalTarget, days: goalDays) }
        } else if target.goalTarget > 0 {
            target.clearGoal()
        }

        switch frequencyMode {
        case "weekly":
            target.frequency = .timesPerWeek
            target.timesPerWeek = timesPerWeek
            target.weekdaysMask = 0
        case "days":
            target.frequency = .daily
            target.timesPerWeek = 7
            target.weekdaysMask = HabitSchedule.mask(for: weekdays)
        default:
            target.frequency = .daily
            target.timesPerWeek = 7
            target.weekdaysMask = 0
        }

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
            if metric == .water {
                target.targetValue = HealthMetric.parseTarget(waterTargetText) ?? metric.defaultTarget
            } else if metric.targetIsClockTime {
                target.targetValue = HealthMetric.bedtimeValue(for: bedtimeTarget)
            } else {
                target.targetValue = HealthMetric.parseTarget(targetText) ?? metric.defaultTarget
            }
        } else if target.healthKitTypeIdentifier != nil {
            target.healthKitTypeIdentifier = nil
            target.targetValue = 1
        }
        if isWorkoutMetric {
            target.workoutTypeRaw = workoutTypeRaw
            target.windowStartMinute = windowOn ? Self.minute(from: windowStart) : -1
            target.windowEndMinute = windowOn ? Self.minute(from: windowEnd) : -1
        } else {
            target.workoutTypeRaw = 0
            target.windowStartMinute = -1
            target.windowEndMinute = -1
        }
        target.kind = kind
        target.dayPart = DayPart(rawValue: dayPartRaw)
        switch kind {
        case .count:
            target.targetValue = HealthMetric.parseTarget(countTargetText) ?? 8
            target.unit = unit.trimmingCharacters(in: .whitespaces)
        case .quit:
            target.targetValue = 1
            target.unit = ""
            target.frequency = .daily
            target.timesPerWeek = 7
            target.weekdaysMask = 0
        case .check:
            if metric == nil { target.targetValue = 1 }
            target.unit = ""
        }
        ReminderScheduler.sync(target)
        try? context.save()
        if let metric {
            _ = await HealthSync.reader.requestAccess(to: [metric])
            // Damla düğmesiyle eklenen su Sağlık'a da yazılsın (izin verilirse).
            if metric == .water, HealthWriter.isAvailable, !QuickLog.writesToHealth,
               await HealthWriter.requestIntakeAccess() {
                UserDefaults.standard.set(true, forKey: QuickLog.healthKey)
            }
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

/// Haftanın günleri için yedi yuvarlak düğme; sıra telefonun takvim ayarına uyar.
private struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    private var ordered: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }

    var body: some View {
        // Tek harfli kısaltmalar Türkçede karışıyor (P, P, P / C, C); üç harfli olanlar kullanılır.
        let symbols = Calendar.current.shortStandaloneWeekdaySymbols
        let names = Calendar.current.standaloneWeekdaySymbols
        HStack(spacing: 6) {
            ForEach(ordered, id: \.self) { weekday in
                let on = selection.contains(weekday)
                Button {
                    if on { selection.remove(weekday) } else { selection.insert(weekday) }
                } label: {
                    Text(verbatim: symbols[weekday - 1])
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? Color.green : Color.secondary.opacity(0.15), in: Circle())
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: names[weekday - 1]))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("weekday\(weekday)")
            }
        }
        .padding(.vertical, 2)
    }
}
