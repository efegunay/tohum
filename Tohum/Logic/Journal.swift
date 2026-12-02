import Foundation
import SwiftData

/// Günlükte seçilebilen ruh halleri. Veritabanına `rawValue` yazılır.
enum JournalMood: String, CaseIterable, Identifiable {
    case great, good, okay, low, bad

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .great: "😄"
        case .good: "🙂"
        case .okay: "😐"
        case .low: "😕"
        case .bad: "😢"
        }
    }

    var label: String {
        switch self {
        case .great: String(localized: "Harika")
        case .good: String(localized: "İyi")
        case .okay: String(localized: "Normal")
        case .low: String(localized: "Keyifsiz")
        case .bad: String(localized: "Kötü")
        }
    }
}

/// Her güne bir soru. Aynı gün hep aynı soru gelir, günler ilerledikçe sorular döner.
enum JournalPrompts {
    static var all: [String] {
        [
            String(localized: "Bugün seni en çok ne mutlu etti?"),
            String(localized: "Bugün neyi iyi yaptın?"),
            String(localized: "Bugün seni ne zorladı, nasıl başa çıktın?"),
            String(localized: "Bugün kime ya da neye minnettarsın?"),
            String(localized: "Yarın için tek bir önceliğin olsa ne olurdu?"),
            String(localized: "Bugün kendin hakkında ne fark ettin?"),
            String(localized: "Bugün enerjini ne yükseltti, ne düşürdü?"),
            String(localized: "Bugünü tek cümleyle anlatsan ne derdin?"),
            String(localized: "Alışkanlıkların bugün sana nasıl hissettirdi?"),
            String(localized: "Bugün ertelediğin bir şey var mı? Neden?"),
        ]
    }

    static func index(for date: Date, count: Int, calendar: Calendar = .current) -> Int {
        guard count > 0 else { return 0 }
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        return ((day % count) + count) % count
    }

    static func prompt(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let prompts = all
        return prompts[index(for: date, count: prompts.count, calendar: calendar)]
    }
}

enum JournalActions {
    /// Verilen güne ait günlük kaydı. Her gün için tek kayıt tutulur; iki cihazda
    /// aynı gün yazılmışsa en son yazılan (daha uzun olan) öne alınır.
    static func entry(for date: Date, in context: ModelContext, calendar: Calendar = .current) -> JournalEntry? {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { $0.date >= start && $0.date < end }
        )
        let found = (try? context.fetch(descriptor)) ?? []
        return found.max { $0.text.count < $1.text.count }
    }

    /// Günün kaydını yazar ya da günceller. Boş kayıt oluşturmaz.
    @discardableResult
    static func save(
        date: Date,
        mood: JournalMood?,
        text: String,
        prompt: String,
        keepEmpty: Bool = false,
        in context: ModelContext,
        calendar: Calendar = .current
    ) -> JournalEntry? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = entry(for: date, in: context, calendar: calendar)
        // Yazı ve ruh hali boş olsa da fotoğraf ya da ses notu varsa kayıt tutulur.
        if trimmed.isEmpty && mood == nil && !keepEmpty {
            if let existing { context.delete(existing) }
            attachments(for: date, in: context, calendar: calendar).forEach(context.delete)
            try? context.save()
            return nil
        }
        let entry = existing ?? JournalEntry(date: calendar.startOfDay(for: date))
        if existing == nil { context.insert(entry) }
        entry.mood = mood?.rawValue ?? ""
        entry.text = trimmed
        if entry.prompt.isEmpty { entry.prompt = prompt }
        try? context.save()
        return entry
    }

    /// Bugünün kaydının sonuna bir not ekler; kayıt yoksa oluşturur. Ruh haline dokunmaz.
    @discardableResult
    static func append(
        _ note: String,
        date: Date = Date(),
        in context: ModelContext,
        calendar: Calendar = .current
    ) -> JournalEntry? {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return entry(for: date, in: context, calendar: calendar) }
        let existing = entry(for: date, in: context, calendar: calendar)
        let text = [existing?.text ?? "", trimmed].filter { !$0.isEmpty }.joined(separator: "\n\n")
        return save(
            date: date,
            mood: existing.flatMap { JournalMood(rawValue: $0.mood) },
            text: text,
            prompt: existing?.prompt ?? "",
            in: context,
            calendar: calendar
        )
    }

    // MARK: Fotoğraf ve ses notları

    /// Günün ekleri, eklenme sırasıyla.
    static func attachments(for date: Date, in context: ModelContext, calendar: Calendar = .current) -> [JournalAttachment] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let descriptor = FetchDescriptor<JournalAttachment>(
            predicate: #Predicate { $0.day >= start && $0.day < end },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    @discardableResult
    static func addAttachment(
        _ kind: JournalAttachmentKind,
        data: Data,
        duration: Double = 0,
        date: Date,
        createdAt: Date = Date(),
        in context: ModelContext,
        calendar: Calendar = .current
    ) -> JournalAttachment {
        let attachment = JournalAttachment(
            day: calendar.startOfDay(for: date), kind: kind, data: data, duration: duration, createdAt: createdAt
        )
        context.insert(attachment)
        return attachment
    }

    /// Bir günün kaydını ekleriyle birlikte siler.
    static func delete(_ entry: JournalEntry, in context: ModelContext, calendar: Calendar = .current) {
        attachments(for: entry.date, in: context, calendar: calendar).forEach(context.delete)
        context.delete(entry)
        try? context.save()
    }
}
