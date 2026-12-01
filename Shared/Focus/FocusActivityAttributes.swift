import Foundation
import ActivityKit

/// Odak oturumunun kilit ekranı ve Dynamic Island görünümüyle paylaştığı veri.
/// Uygulama ve widget aynı tanımı kullanır.
struct FocusActivityAttributes: ActivityAttributes {

    /// Oturum boyunca değişen durum.
    struct ContentState: Codable, Hashable {
        var phase: Phase
        /// Sistem bu aralıkta sayacı kendi sayar (uygulama uyurken bile).
        var timerStart: Date
        var timerEnd: Date
        /// true: geri sayım. false: ileri sayım (kronometre ya da süre dolduktan sonrası).
        var countsDown: Bool
        /// Doluysa sayaç bu anda donmuştur (duraklatma ya da mola).
        var pausedAt: Date?
        /// Süre dolmuş ve kullanıcı devam etmiş. Mola ya da duraklatmada da taşınır ki
        /// kilit ekranından sürdürünce geri sayıma değil ileri sayıma dönülsün.
        var isOverrun: Bool = false
    }

    /// Oturum boyunca sabit.
    var habitName: String
    var habitIcon: String

    enum Phase: String, Codable, Hashable {
        case running   // odaklanıyor
        case paused    // duraklatıldı
        case onBreak   // molada
        case overrun   // süre doldu, devam ediyor
    }
}

// Kilit ekranındaki düğmeler yalnızca bu saf dönüşümleri kullanır; uygulamanın
// ekranındaki duruma ihtiyaç duymaz. Uygulama öne gelince aynı durumdan kendini eşitler.
extension FocusActivityAttributes.ContentState {

    /// Çalışan sayacı şu an dondurur (duraklat).
    func paused(at now: Date = Date()) -> Self {
        guard pausedAt == nil else { return self }
        var copy = self
        copy.pausedAt = now
        copy.phase = .paused
        return copy
    }

    /// Molaya geçer: sayaç donar, mola süresi bu andan itibaren sayılır.
    func startedBreak(at now: Date = Date()) -> Self {
        guard pausedAt == nil else { return self }
        var copy = self
        copy.pausedAt = now
        copy.phase = .onBreak
        return copy
    }

    /// Kaldığı yerden devam: kalan süreyi koruyarak aralığı ileri kaydırır.
    func resumed(at now: Date = Date()) -> Self {
        guard let pausedAt else { return self }
        let delta = now.timeIntervalSince(pausedAt)
        var copy = self
        copy.timerStart = timerStart.addingTimeInterval(delta)
        copy.timerEnd = timerEnd.addingTimeInterval(delta)
        copy.pausedAt = nil
        copy.phase = isOverrun ? .overrun : .running
        return copy
    }

    /// Kilit ekranındaki Mola / Devam düğmesi. Çalışıyorsa molaya geçer, donmuşsa sürdürür.
    /// Biten bir molanın süresi (saniye) ikinci değer olarak döner.
    func toggled(at now: Date = Date()) -> (state: Self, finishedBreakSeconds: Int?) {
        guard let pausedAt else {
            return (startedBreak(at: now), nil)
        }
        let breakSeconds = phase == .onBreak ? max(0, Int(now.timeIntervalSince(pausedAt))) : nil
        return (resumed(at: now), breakSeconds)
    }
}
