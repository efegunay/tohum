import Foundation
import SwiftData

/// Otomatik haftalık yedek: açıksa haftada bir, uygulama açıldığında Dosyalar'daki
/// Tohum klasörüne bir yedek dosyası yazar ve en yeni dört dosyayı tutar.
enum AutoBackup {
    static let enabledKey = "autoBackup"
    static let lastKey = "autoBackupLast"
    static let keepCount = 4
    static let intervalDays = 7
    static let filePrefix = "Tohum-otomatik-"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static var lastRun: Date? {
        let stamp = UserDefaults.standard.double(forKey: lastKey)
        return stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
    }

    /// Yedeklerin yazıldığı klasör (Dosyalar > iPhone'umda > Tohum > Yedekler). Testlerde geçici klasör.
    static var directory: URL {
        let base = SharedStore.currentMode == .memory
            ? FileManager.default.temporaryDirectory
            : (FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
        return base.appending(path: "Yedekler", directoryHint: .isDirectory)
    }

    /// Son yedekten bu yana yedi gün geçti mi (ya da hiç yedek alınmadı mı)?
    static func isDue(last: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let last else { return true }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day ?? 0
        return days >= intervalDays
    }

    static func fileName(now: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "%@%04d-%02d-%02d.json", filePrefix, parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Silinecek eski otomatik yedekler: en yeni `keep` dosya dışındakiler.
    /// Adlar tarihle bittiği için alfabetik sıra tarih sırasıdır. Kullanıcının başka dosyalarına dokunulmaz.
    static func stale(names: [String], keep: Int = keepCount) -> [String] {
        let ours = names.filter { $0.hasPrefix(filePrefix) && $0.hasSuffix(".json") }.sorted(by: >)
        return Array(ours.dropFirst(keep))
    }

    /// Yedeği hemen yazar ve eski dosyaları temizler. Klasör Dosyalar uygulamasında
    /// göründüğü için günlük kilitliyken günlük yazıları otomatik yedeğe girmez; onlar
    /// yalnızca kimlik doğrulanarak alınan "Yedek al" dosyasında olur.
    @MainActor
    @discardableResult
    static func runNow(in context: ModelContext, now: Date = Date(), includeJournal: Bool? = nil) throws -> URL {
        let folder = directory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: fileName(now: now))
        let withJournal = includeJournal ?? !JournalLock.shared.isEnabled
        let file = Backup.make(in: context, now: now, includeJournal: withJournal)
        // Telefon kilitliyken dosya okunamaz (yalnızca uygulama açıkken yazılır).
        try Backup.encode(file).write(to: url, options: [.atomic, .completeFileProtection])
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: lastKey)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in stale(names: names) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
        return url
    }

    /// Ayar açıksa ve vakti geldiyse yedek alır. Yedek alındıysa true döner.
    @MainActor
    @discardableResult
    static func runIfDue(in context: ModelContext, now: Date = Date()) -> Bool {
        guard isEnabled, SharedStore.currentMode != .memory, isDue(last: lastRun, now: now) else { return false }
        return (try? runNow(in: context, now: now)) != nil
    }
}
