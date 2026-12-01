import Foundation

/// Odak sayacının saf, test edilebilir çekirdeği. Yalnızca hesap yapar:
/// duvar saatinden ilerletme, kilit ekranındaki durumla eşitleme ve kaydedilecek süre.
/// Ekran, zamanlayıcı ve veritabanı burada yok.
struct FocusTimerState: Equatable, Codable {
    var isStopwatch: Bool
    var totalSeconds: Int
    var secondsRemaining: Int
    var isOverrun: Bool = false
    var overrunSeconds: Int = 0
    var elapsedSeconds: Int = 0

    typealias LiveState = FocusActivityAttributes.ContentState
    typealias Phase = FocusActivityAttributes.Phase

    static func countdown(minutes: Int) -> FocusTimerState {
        FocusTimerState(isStopwatch: false, totalSeconds: minutes * 60, secondsRemaining: minutes * 60)
    }

    static var stopwatch: FocusTimerState {
        FocusTimerState(isStopwatch: true, totalSeconds: 0, secondsRemaining: 0)
    }

    // MARK: Türetilmiş değerler

    /// Kaydedilecek çalışma süresi (saniye): kronometrede geçen süre,
    /// geri sayımda tüketilen kısım + süre dolduktan sonra devam edilen kısım.
    var workedSeconds: Int {
        isStopwatch ? elapsedSeconds : (totalSeconds - secondsRemaining + overrunSeconds)
    }

    /// Çalışan sayacın başlangıç anından bu yana saydığı değer.
    var anchorOffset: Int {
        if isStopwatch { return elapsedSeconds }
        if isOverrun { return overrunSeconds }
        return totalSeconds - secondsRemaining
    }

    /// Halkanın doluluk oranı (1 = dolu).
    var progress: Double {
        if isStopwatch || isOverrun || totalSeconds <= 0 { return 1 }
        return Double(secondsRemaining) / Double(totalSeconds)
    }

    /// Ekranda gösterilen saniye değeri.
    var displaySeconds: Int {
        if isStopwatch { return elapsedSeconds }
        if isOverrun { return overrunSeconds }
        return secondsRemaining
    }

    // MARK: Duvar saatinden ilerletme

    /// Çalışan sayacı `runAnchor`'dan `now`'a göre günceller.
    /// Geri sayım bu çağrıda sıfıra ulaştıysa true döner.
    @discardableResult
    mutating func advance(runAnchor: Date, now: Date) -> Bool {
        let elapsed = max(0, Int(now.timeIntervalSince(runAnchor)))
        if isStopwatch {
            elapsedSeconds = elapsed
            return false
        }
        if isOverrun {
            overrunSeconds = elapsed
            return false
        }
        if elapsed < totalSeconds {
            secondsRemaining = totalSeconds - elapsed
            return false
        }
        secondsRemaining = 0
        return true
    }

    // MARK: Kilit ekranıyla eşitleme

    /// Kilit ekranındaki durumdan gösterilen değeri yazar. Referans an:
    /// donmuşsa (duraklat / mola) `pausedAt`, çalışıyorsa `now`.
    mutating func sync(from live: LiveState, now: Date) {
        let reference = live.pausedAt ?? now
        if live.countsDown {
            secondsRemaining = max(0, Int(live.timerEnd.timeIntervalSince(reference)))
        } else if isStopwatch {
            elapsedSeconds = max(0, Int(reference.timeIntervalSince(live.timerStart)))
        } else {
            isOverrun = true
            secondsRemaining = 0
            overrunSeconds = max(0, Int(reference.timeIntervalSince(live.timerStart)))
        }
    }

    /// "Bitir" işlenmeden önce değerleri duvar saatine getirir. Uygulama askıdayken
    /// ekrandaki değerler eskir; kilit ekranı durumu varsa ondan, yoksa çalışıyorsa
    /// başlangıç anından hesaplanır.
    mutating func catchUp(live: LiveState?, runAnchor: Date?, isRunning: Bool, now: Date) {
        if let live {
            sync(from: live, now: now)
        } else if isRunning, let runAnchor {
            advance(runAnchor: runAnchor, now: now)
        }
    }

    /// Uygulama öne gelince kilit ekranındaki duruma göre ne yapılması gerektiği.
    enum ReconcileAction: Equatable {
        case none
        /// Kilit ekranından molaya geçilmiş: o andan itibaren mola başlat.
        case enterBreak(startedAt: Date)
        /// Kilit ekranında donmuş ama ekrandaki sayaç çalışıyor: durdur.
        case freeze
        /// Kilit ekranında çalışıyor: (varsa moladan çık) değeri eşitle, sayacı sürdür.
        case run
    }

    static func reconcileAction(live: LiveState, isOnBreak: Bool, isRunning: Bool, now: Date) -> ReconcileAction {
        if live.phase == .onBreak {
            return isOnBreak ? .none : .enterBreak(startedAt: live.pausedAt ?? now)
        }
        if live.pausedAt != nil || live.phase == .paused {
            return isRunning ? .freeze : .none
        }
        return .run
    }

    // MARK: Kilit ekranı içeriği

    /// O anki değerlerden kilit ekranı durumunu üretir. Süre dolduktan sonra
    /// yalnızca "çalışıyor" isteği `.overrun` olur; duraklatma ve mola öyle kalır.
    func liveState(_ requested: Phase, now: Date) -> LiveState {
        let frozen = requested == .paused || requested == .onBreak
        let pausedAt: Date? = frozen ? now : nil
        let farEnd = now.addingTimeInterval(8 * 60 * 60)

        if isStopwatch {
            return LiveState(phase: frozen ? requested : .running,
                             timerStart: now.addingTimeInterval(-Double(elapsedSeconds)),
                             timerEnd: farEnd,
                             countsDown: false, pausedAt: pausedAt)
        }
        if isOverrun || requested == .overrun {
            return LiveState(phase: frozen ? requested : .overrun,
                             timerStart: now.addingTimeInterval(-Double(overrunSeconds)),
                             timerEnd: farEnd,
                             countsDown: false, pausedAt: pausedAt,
                             isOverrun: true)
        }
        return LiveState(phase: frozen ? requested : .running,
                         timerStart: now.addingTimeInterval(-Double(totalSeconds - secondsRemaining)),
                         timerEnd: now.addingTimeInterval(Double(secondsRemaining)),
                         countsDown: true, pausedAt: pausedAt)
    }
}
