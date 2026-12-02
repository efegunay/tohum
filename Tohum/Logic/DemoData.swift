#if DEBUG
import Foundation
import SwiftData

/// App Store ekran görüntüleri için örnek veri. Yalnızca hata ayıklama derlemesinde ve
/// `-uiTesting -demoData` ile açılınca (geçici, bellekteki veritabanına) yüklenir.
enum DemoData {
    static let argument = "-demoData"

    static var isRequested: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-uiTesting") && args.contains(argument)
    }

    @MainActor
    static func loadIfRequested(into context: ModelContext) {
        guard isRequested,
              ((try? context.fetchCount(FetchDescriptor<Habit>())) ?? 0) == 0 else { return }
        load(into: context)
    }

    private struct Spec {
        let tr: String, en: String, icon: String, color: String
        var kind: HabitKind = .check
        var target: Double = 1
        var dayPart: DayPart?
        /// Son 35 günün kaçında yapıldı (0...1); bugün ayrıca `today` ile belirlenir.
        var rate: Double
        var today: Double
    }

    @MainActor
    static func load(into context: ModelContext, now: Date = Date()) {
        let english = Locale.preferredLanguages.first?.hasPrefix("en") ?? false
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let specs = [
            Spec(tr: "Kitap oku 20 dk", en: "Read for 20 min", icon: "book", color: "green",
                 dayPart: .evening, rate: 0.85, today: 1),
            Spec(tr: "Su iç", en: "Drink water", icon: "drop", color: "blue",
                 kind: .count, target: 8, rate: 0.75, today: 5),
            Spec(tr: "Sabah yürüyüşü", en: "Morning walk", icon: "figure.walk", color: "orange",
                 dayPart: .morning, rate: 0.7, today: 1),
            Spec(tr: "Meditasyon", en: "Meditate", icon: "brain.head.profile", color: "purple",
                 dayPart: .morning, rate: 0.6, today: 0),
            Spec(tr: "Şekersiz gün", en: "No sugar", icon: "leaf", color: "teal",
                 kind: .quit, rate: 1, today: 1),
            Spec(tr: "İspanyolca çalış", en: "Practice Spanish", icon: "character.book.closed", color: "pink",
                 rate: 0.55, today: 0),
        ]

        // Her alışkanlık için tekrarlanabilir ama düzensiz görünen bir desen.
        var seed: UInt64 = 42
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 31)
        }

        for (order, spec) in specs.enumerated() {
            let habit = Habit(name: english ? spec.en : spec.tr, icon: spec.icon, colorName: spec.color)
            habit.kind = spec.kind
            habit.targetValue = spec.target
            habit.dayPart = spec.dayPart
            habit.sortOrder = order
            habit.createdAt = calendar.date(byAdding: .day, value: -60, to: today) ?? today
            context.insert(habit)
            // Kitap ve İspanyolca için son günlerde odak oturumları.
            if order == 0 || order == 5 {
                for offset in 0..<6 {
                    guard let start = calendar.date(byAdding: .minute, value: -(offset * 1440 + 180), to: now) else { continue }
                    let minutes = [25, 40, 30, 45, 25, 35][offset]
                    let session = FocusSession(habitID: habit.id, startedAt: start, plannedMinutes: minutes)
                    session.actualMinutes = minutes
                    session.endedAt = start.addingTimeInterval(Double(minutes) * 60)
                    session.completed = true
                    context.insert(session)
                }
            }
            guard spec.kind != .quit else { continue }
            for offset in 1...34 {
                guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
                // Son günler hep yapılmış olsun ki seriler görünsün.
                if offset <= 6 || random() < spec.rate {
                    context.insert(HabitLog(habit: habit, day: day, value: spec.target))
                }
            }
            if spec.today > 0 {
                let source: LogSource = spec.today >= spec.target ? .manual : .partial
                context.insert(HabitLog(habit: habit, day: today, value: spec.today, source: source))
            }
        }

        let entries: [(Int, JournalMood, String, String)] = [
            (0, .great, "Sabah yürüyüşünde güneş doğarken sahile indim. Gün çok güzel başladı.",
             "Walked down to the beach at sunrise this morning. The day started beautifully."),
            (1, .good, "İspanyolca dersinde ilk kez bütün bir sohbeti anladım.",
             "Understood a whole conversation in Spanish class for the first time."),
            (2, .okay, "Yoğun bir iş günüydü ama akşam kitabıma vakit ayırdım.",
             "A busy work day, but I still made time for my book in the evening."),
            (4, .good, "Arkadaşlarla uzun bir kahvaltı. Şekersiz gün serim devam ediyor.",
             "Long breakfast with friends. My no-sugar streak keeps going."),
            (5, .low, "Biraz yorgunum, erken yatacağım.", "A bit tired today, going to bed early."),
        ]
        for (offset, mood, tr, en) in entries {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let entry = JournalEntry(date: day, mood: mood.rawValue)
            entry.prompt = JournalPrompts.prompt(for: day)
            entry.text = english ? en : tr
            context.insert(entry)
        }
        // Ruh hali takvimi dolu görünsün diye geçmiş günlere kısa kayıtlar.
        let moods: [JournalMood] = [.good, .great, .okay, .good, .good, .low, .great, .good]
        for offset in 6...28 where offset % 2 == 0 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            context.insert(JournalEntry(date: day, mood: moods[offset % moods.count].rawValue))
        }

        try? context.save()
        UserDefaults.standard.set(true, forKey: IntroView.defaultsKey)
    }
}
#endif
