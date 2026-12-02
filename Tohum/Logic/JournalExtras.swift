import Foundation

/// Günlükte arama: büyük/küçük harf ve aksan (ı/i, ş/s, ğ/g) ayrımı yapmadan.
enum JournalSearch {
    static func normalized(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "ı", with: "i")
    }

    /// Sorgudaki her kelime yazıda, soruda ya da AI yorumunda geçmeli.
    static func matches(text: String, prompt: String = "", comment: String = "", query: String) -> Bool {
        let words = normalized(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = normalized([text, prompt, comment].joined(separator: "\n"))
        return words.allSatisfy { haystack.contains($0) }
    }

    static func filter(_ entries: [JournalEntry], query: String) -> [JournalEntry] {
        entries.filter {
            matches(text: $0.text, prompt: $0.prompt, comment: $0.aiComment ?? "", query: query)
        }
    }
}

/// Ruh hali takvimi için ay ızgarası.
enum MoodCalendar {
    /// Ayın günleri, haftanın ilk gününe göre baştan boşluklarla (nil) hizalanmış.
    /// Uzunluk her zaman 7'nin katıdır.
    static func grid(for month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayCount = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }
        let first = interval.start
        let weekday = calendar.component(.weekday, from: first)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<dayCount {
            cells.append(calendar.date(byAdding: .day, value: offset, to: first))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }

    /// Haftanın günlerinin kısa adları, takvimin ilk gününden başlayarak.
    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    /// Gün başına ruh hali. Aynı güne iki kayıt varsa ruh hali işaretli olan alınır.
    static func moods(from entries: [(date: Date, mood: String)], calendar: Calendar = .current) -> [Date: JournalMood] {
        var result: [Date: JournalMood] = [:]
        for entry in entries {
            guard let mood = JournalMood(rawValue: entry.mood) else { continue }
            result[calendar.startOfDay(for: entry.date)] = mood
        }
        return result
    }

    /// Ayda her ruh halinden kaç gün var; en çoktan aza.
    static func counts(in month: Date, moods: [Date: JournalMood], calendar: Calendar = .current) -> [(mood: JournalMood, count: Int)] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        var tally: [JournalMood: Int] = [:]
        for (day, mood) in moods where interval.contains(day) {
            tally[mood, default: 0] += 1
        }
        return JournalMood.allCases
            .compactMap { mood in tally[mood].map { (mood: mood, count: $0) } }
            .sorted { $0.count > $1.count }
    }
}

/// Haftalık AI özeti için modele verilen bir günün ve bir alışkanlığın özeti.
struct WeeklySummaryDay: Equatable {
    var date: Date
    var moodLabel: String?
    var text: String
}

struct WeeklySummaryHabit: Equatable {
    var name: String
    /// Son yedi günde kaç gün yapıldı.
    var doneDays: Int
    var isQuit: Bool = false
}

enum WeeklySummaryPrompt {
    static let instructions = """
    Bir alışkanlık ve günlük uygulamasında kullanıcının son yedi gününü özetliyorsun. Sana günlük yazıları, \
    işaretlediği ruh halleri ve alışkanlıklarını kaç gün yaptığı verilecek. Kullanıcı özeti haftanın sonunda \
    kendi haftasına dışarıdan bakmak için okuyacak.

    Yazılarda ve sayılarda gerçekten görünen şeylere dayan: tekrar eden bir konu, ruh haliyle alışkanlıklar \
    arasında göze çarpan bir bağ, iyi giden ve aksayan bir alışkanlık. Veride olmayan bir şeyi uydurma; veri azsa \
    bunu kısaca söyle ve az şey yaz. Sıcak ama dürüst ol; abartılı övgü ve genel geçer motivasyon cümleleri yazma. \
    Gelecek hafta için en fazla bir küçük, somut öneri ver. Tıbbi ya da psikolojik teşhis koyma. Kullanıcı kendine \
    zarar vermekten ya da ağır bir bunalımdan söz ediyorsa bunu ciddiye al ve güvendiği birine ya da bir uzmana \
    ulaşmasını nazikçe öner.

    Biçim: en fazla altı cümle, düz metin, başlık ya da madde işareti yok. Kullanıcının yazdığı dilde yanıt ver.
    """

    static func message(days: [WeeklySummaryDay], habits: [WeeklySummaryHabit], calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "d MMMM EEEE"

        var lines = ["Son yedi günün özeti için veriler."]
        lines.append("")
        lines.append("Alışkanlıklar:")
        if habits.isEmpty {
            lines.append("(Alışkanlık yok.)")
        }
        for habit in habits {
            let detail = habit.isQuit
                ? "bırakmaya çalışıyor, 7 günün \(habit.doneDays) gününde uzak durdu"
                : "7 günün \(habit.doneDays) gününde yapıldı"
            lines.append("- \(habit.name): \(detail)")
        }
        lines.append("")
        lines.append("Günlük:")
        if days.isEmpty {
            lines.append("(Bu hafta günlük yazılmadı.)")
        }
        for day in days.sorted(by: { $0.date < $1.date }) {
            var header = formatter.string(from: day.date)
            if let mood = day.moodLabel, !mood.isEmpty { header += " (ruh hali: \(mood))" }
            lines.append("\(header):")
            lines.append(day.text.isEmpty ? "(Yazı yok, yalnızca ruh hali işaretlendi.)" : day.text)
            lines.append("")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Son yedi gün: bugün dahil, geriye doğru.
    static func window(now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }
}

/// Alınan haftalık özetler telefonda saklanır (hafta başına bir tane).
enum WeeklySummaryStore {
    static let defaultsKey = "journal.weeklySummaries"

    struct Saved: Codable, Equatable {
        var text: String
        var createdAt: Date
    }

    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", parts.yearForWeekOfYear ?? 0, parts.weekOfYear ?? 0)
    }

    static func all(in defaults: UserDefaults = .standard) -> [String: Saved] {
        guard let data = defaults.data(forKey: defaultsKey) else { return [:] }
        return (try? JSONDecoder().decode([String: Saved].self, from: data)) ?? [:]
    }

    static func summary(for date: Date = Date(), calendar: Calendar = .current, in defaults: UserDefaults = .standard) -> Saved? {
        all(in: defaults)[key(for: date, calendar: calendar)]
    }

    static func save(_ text: String, for date: Date = Date(), calendar: Calendar = .current, in defaults: UserDefaults = .standard) {
        var saved = all(in: defaults)
        saved[key(for: date, calendar: calendar)] = Saved(text: text, createdAt: date)
        // Eski haftalar birikmesin: en yeni 12 hafta tutulur.
        let kept = saved.sorted { $0.key > $1.key }.prefix(12)
        if let data = try? JSONEncoder().encode(Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}
