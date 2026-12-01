import Foundation

/// Odak sırasında mola önerileri. Yalnızca hesap yapar; ekran burada yok.
enum FocusCoach {
    /// Ayar anahtarı. Varsayılan açık.
    static let defaultsKey = "focusBreakSuggestions"
    /// Aralıksız bu kadar çalışınca mola önerilir (saniye).
    /// Ekran testleri `-focusBreakStretchSeconds 2` ile kısaltabilir.
    static var workStretch: Int {
        let override = UserDefaults.standard.integer(forKey: "focusBreakStretchSeconds")
        return override > 0 ? override : 25 * 60
    }

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true
    }

    /// Son moladan (ya da "Sonra" denmesinden) bu yana aralıksız çalışılan süre doldu mu?
    static func suggestsBreak(workedSeconds: Int, workedAtLastBreak: Int, stretch: Int = workStretch) -> Bool {
        workedSeconds - workedAtLastBreak >= stretch
    }

    /// Önerilen mola süresi (dakika): her dördüncü mola uzun.
    static func suggestedBreakMinutes(breaksTaken: Int) -> Int {
        (breaksTaken + 1) % 4 == 0 ? 15 : 5
    }

    /// Mola önerilen süreyi geçti mi?
    static func breakRanLong(breakSeconds: Int, breaksTaken: Int) -> Bool {
        breakSeconds >= suggestedBreakMinutes(breaksTaken: breaksTaken) * 60
    }
}
