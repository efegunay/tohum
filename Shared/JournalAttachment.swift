import Foundation
import SwiftData

enum JournalAttachmentKind: String, CaseIterable {
    case photo, audio
}

/// Günlüğe eklenen fotoğraf ya da ses notu. Kayıt güne bağlıdır (her güne tek günlük kaydı var).
/// CloudKit kuralları (bkz. Habit.swift): her alanın varsayılanı var ya da opsiyonel, ilişki yok.
/// İçerik veritabanının dışında dosya olarak saklanır; iCloud'a kullanıcının kendi hesabında gider.
@Model
final class JournalAttachment {
    var id: UUID = UUID()
    /// Ait olduğu gün (gün başlangıcı).
    var day: Date = Date()
    var kindRaw: String = JournalAttachmentKind.photo.rawValue
    @Attribute(.externalStorage) var data: Data?
    /// Ses notunun süresi (saniye). Fotoğrafta 0.
    var duration: Double = 0
    var createdAt: Date = Date()

    init(day: Date, kind: JournalAttachmentKind, data: Data, duration: Double = 0, createdAt: Date = Date()) {
        self.day = day
        self.kindRaw = kind.rawValue
        self.data = data
        self.duration = duration
        self.createdAt = createdAt
    }

    var kind: JournalAttachmentKind { JournalAttachmentKind(rawValue: kindRaw) ?? .photo }
}
