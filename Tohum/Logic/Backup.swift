import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Yedek dosyasının biçimi. Düz JSON; kullanıcı verisini istediği yere taşıyabilsin.
/// Fotoğraf ve ses notları dosyayı çok büyüteceği için yedeğe girmez (iCloud'da durur).
struct BackupFile: Codable, Equatable {
    static let currentVersion = 1

    var version: Int = BackupFile.currentVersion
    var exportedAt: Date
    var habits: [HabitRecord] = []
    var journal: [JournalRecord] = []
    var focus: [FocusRecord] = []

    struct HabitRecord: Codable, Equatable {
        var id: UUID
        var name: String
        var icon: String
        var colorName: String
        var frequencyRaw: String
        var timesPerWeek: Int
        var weekdaysMask: Int
        var kindRaw: String
        var dayPartRaw: String
        var workoutTypeRaw: Int
        var windowStartMinute: Int
        var windowEndMinute: Int
        var targetValue: Double
        var unit: String
        var reminderHour: Int?
        var reminderMinute: Int?
        var healthKitTypeIdentifier: String?
        var isArchived: Bool
        var sortOrder: Int
        var createdAt: Date
        // Sonradan eklenen alanlar opsiyoneldir ki eski yedekler de okunabilsin.
        var goalTarget: Int?
        var goalDays: Int?
        var goalStartedAt: Date?
        var goalReachedAt: Date?
        var badgeCount: Int?
        var logs: [LogRecord]
    }

    struct LogRecord: Codable, Equatable {
        var id: UUID
        var day: Date
        var value: Double
        var sourceRaw: String
        var createdAt: Date
    }

    struct JournalRecord: Codable, Equatable {
        var id: UUID
        var date: Date
        var mood: String
        var prompt: String
        var text: String
        var aiComment: String?
    }

    struct FocusRecord: Codable, Equatable {
        var id: UUID
        var habitID: UUID?
        var startedAt: Date
        var endedAt: Date?
        var plannedMinutes: Int
        var actualMinutes: Int
        var completed: Bool
        var breakCount: Int
        var breakMinutes: Int
        var note: String
    }
}

enum BackupError: LocalizedError, Equatable {
    case unreadable
    case newerVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unreadable:
            String(localized: "Bu dosya bir Tohum yedeği değil ya da bozulmuş.")
        case .newerVersion:
            String(localized: "Bu yedek Tohum'un daha yeni bir sürümüyle alınmış. Önce uygulamayı güncelle.")
        }
    }
}

enum Backup {
    struct RestoreResult: Equatable {
        var habits = 0
        var logs = 0
        var journal = 0
        var focus = 0

        var isEmpty: Bool { habits + logs + journal + focus == 0 }
    }

    // MARK: Dışa aktarma

    /// `includeJournal` false: günlük yazıları dosyaya girmez (günlük kilitliyken otomatik yedek).
    static func make(in context: ModelContext, now: Date = Date(), includeJournal: Bool = true) -> BackupFile {
        let habits = (try? context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let journal = includeJournal
            ? ((try? context.fetch(FetchDescriptor<JournalEntry>(sortBy: [SortDescriptor(\.date)]))) ?? [])
            : []
        let focus = (try? context.fetch(FetchDescriptor<FocusSession>(sortBy: [SortDescriptor(\.startedAt)]))) ?? []
        return BackupFile(
            exportedAt: now,
            habits: habits.map { habit in
                BackupFile.HabitRecord(
                    id: habit.id, name: habit.name, icon: habit.icon, colorName: habit.colorName,
                    frequencyRaw: habit.frequencyRaw, timesPerWeek: habit.timesPerWeek, weekdaysMask: habit.weekdaysMask,
                    kindRaw: habit.kindRaw, dayPartRaw: habit.dayPartRaw, workoutTypeRaw: habit.workoutTypeRaw,
                    windowStartMinute: habit.windowStartMinute, windowEndMinute: habit.windowEndMinute,
                    targetValue: habit.targetValue, unit: habit.unit,
                    reminderHour: habit.reminderHour, reminderMinute: habit.reminderMinute,
                    healthKitTypeIdentifier: habit.healthKitTypeIdentifier,
                    isArchived: habit.isArchived, sortOrder: habit.sortOrder, createdAt: habit.createdAt,
                    goalTarget: habit.goalTarget, goalDays: habit.goalDays, goalStartedAt: habit.goalStartedAt,
                    goalReachedAt: habit.goalReachedAt, badgeCount: habit.badgeCount,
                    logs: (habit.logs ?? []).sorted { $0.day < $1.day }.map {
                        BackupFile.LogRecord(id: $0.id, day: $0.day, value: $0.value, sourceRaw: $0.sourceRaw, createdAt: $0.createdAt)
                    }
                )
            },
            journal: journal.map {
                BackupFile.JournalRecord(id: $0.id, date: $0.date, mood: $0.mood, prompt: $0.prompt, text: $0.text, aiComment: $0.aiComment)
            },
            focus: focus.map {
                BackupFile.FocusRecord(
                    id: $0.id, habitID: $0.habitID, startedAt: $0.startedAt, endedAt: $0.endedAt,
                    plannedMinutes: $0.plannedMinutes, actualMinutes: $0.actualMinutes, completed: $0.completed,
                    breakCount: $0.breakCount, breakMinutes: $0.breakMinutes, note: $0.note
                )
            }
        )
    }

    static func encode(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let file = try? decoder.decode(BackupFile.self, from: data) else { throw BackupError.unreadable }
        guard file.version <= BackupFile.currentVersion else { throw BackupError.newerVersion(file.version) }
        return file
    }

    /// İşaret kayıtları tablo olarak: her satır bir alışkanlığın bir günü.
    static func csv(_ file: BackupFile, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var rows = ["date,habit,status,value"]
        let lines = file.habits.flatMap { habit in
            habit.logs.map { (day: $0.day, name: habit.name, status: status(for: $0.sourceRaw), value: $0.value) }
        }
        for line in lines.sorted(by: { ($0.day, $0.name) < ($1.day, $1.name) }) {
            let value = line.value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
            rows.append([formatter.string(from: line.day), escape(line.name), line.status, value].joined(separator: ","))
        }
        return rows.joined(separator: "\n") + "\n"
    }

    static func status(for sourceRaw: String) -> String {
        switch LogSource(rawValue: sourceRaw) {
        case .skipped: "skipped"
        case .partial: "partial"
        case .slip: "slip"
        default: "done"
        }
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func fileName(extension ext: String, now: Date = Date(), calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "Tohum-%04d-%02d-%02d.%@", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, ext)
    }

    // MARK: Geri yükleme

    /// Yedeği var olan verinin üstüne ekler. Hiçbir şeyi silmez ve değiştirmez:
    /// aynı kimlikli kayıtlar atlanır, bir güne ikinci günlük kaydı eklenmez.
    @discardableResult
    static func restore(_ file: BackupFile, in context: ModelContext, calendar: Calendar = .current, saveEachHabit: Bool = false) -> RestoreResult {
        var result = RestoreResult()

        let existingHabits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        var habitsByID = Dictionary(existingHabits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for record in file.habits {
            let habit: Habit
            if let existing = habitsByID[record.id] {
                habit = existing
            } else {
                habit = Habit(name: record.name, icon: record.icon, colorName: record.colorName)
                habit.id = record.id
                habit.frequencyRaw = record.frequencyRaw
                habit.timesPerWeek = record.timesPerWeek
                habit.weekdaysMask = record.weekdaysMask
                habit.kindRaw = record.kindRaw
                habit.dayPartRaw = record.dayPartRaw
                habit.workoutTypeRaw = record.workoutTypeRaw
                habit.windowStartMinute = record.windowStartMinute
                habit.windowEndMinute = record.windowEndMinute
                habit.targetValue = record.targetValue
                habit.unit = record.unit
                // Hatırlatma bildirimi izin gerektirir; geri yüklenen alışkanlıkta kapalı gelir.
                habit.healthKitTypeIdentifier = record.healthKitTypeIdentifier
                habit.isArchived = record.isArchived
                habit.sortOrder = record.sortOrder
                habit.createdAt = record.createdAt
                habit.goalTarget = record.goalTarget ?? 0
                habit.goalDays = record.goalDays ?? 0
                habit.goalStartedAt = record.goalStartedAt
                habit.goalReachedAt = record.goalReachedAt
                habit.badgeCount = record.badgeCount ?? 0
                context.insert(habit)
                habitsByID[record.id] = habit
                result.habits += 1
            }
            let knownLogs = Set((habit.logs ?? []).map(\.id))
            // Aynı güne ikinci kayıt eklenmez (ör. iki cihazda ayrı ayrı işaretlenmiş gün).
            var knownDays = Set((habit.logs ?? []).map(\.localDay))
            for log in record.logs where !knownLogs.contains(log.id) && !knownDays.contains(LocalDay.normalize(log.day)) {
                let restored = HabitLog(habit: habit, day: log.day, value: log.value, source: LogSource(rawValue: log.sourceRaw) ?? .manual)
                restored.id = log.id
                restored.day = log.day
                restored.createdAt = log.createdAt
                context.insert(restored)
                knownDays.insert(LocalDay.normalize(log.day))
                result.logs += 1
            }
            if saveEachHabit { try? context.save() }
        }

        let existingJournal = (try? context.fetch(FetchDescriptor<JournalEntry>())) ?? []
        var journalIDs = Set(existingJournal.map(\.id))
        var journalDays = Set(existingJournal.map { calendar.startOfDay(for: $0.date) })
        for record in file.journal {
            let day = calendar.startOfDay(for: record.date)
            guard !journalIDs.contains(record.id), !journalDays.contains(day) else { continue }
            let entry = JournalEntry(date: record.date, mood: record.mood)
            entry.id = record.id
            entry.prompt = record.prompt
            entry.text = record.text
            entry.aiComment = record.aiComment
            context.insert(entry)
            journalIDs.insert(record.id)
            journalDays.insert(day)
            result.journal += 1
        }

        var focusIDs = Set(((try? context.fetch(FetchDescriptor<FocusSession>())) ?? []).map(\.id))
        for record in file.focus where !focusIDs.contains(record.id) {
            let session = FocusSession(habitID: record.habitID, startedAt: record.startedAt, plannedMinutes: record.plannedMinutes)
            session.id = record.id
            session.endedAt = record.endedAt
            session.actualMinutes = record.actualMinutes
            session.completed = record.completed
            session.breakCount = record.breakCount
            session.breakMinutes = record.breakMinutes
            session.note = record.note
            context.insert(session)
            focusIDs.insert(record.id)
            result.focus += 1
        }

        try? context.save()
        return result
    }
}

/// Dosyalar'a kaydetmek için belge sarmalayıcısı.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .pdf] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
