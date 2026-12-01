import Foundation

/// Kilit ekranındaki düğmelerin uygulamaya bıraktığı küçük notlar.
/// Uygulama öne gelince okur ve temizler.
enum FocusBridge {
    private static var defaults: UserDefaults? { UserDefaults(suiteName: SharedStore.appGroupID) }
    private static let endKey = "focus.pendingSessionEnd"
    private static let breaksKey = "focus.pendingBreakSeconds"

    /// Kilit ekranında "Bitir"e basıldı.
    static var pendingSessionEnd: Bool {
        get { defaults?.bool(forKey: endKey) ?? false }
        set {
            if newValue { defaults?.set(true, forKey: endKey) } else { defaults?.removeObject(forKey: endKey) }
        }
    }

    /// Kilit ekranından bitirilen molaların süreleri (saniye).
    static var pendingBreakSeconds: [Int] {
        get { (defaults?.array(forKey: breaksKey) as? [Int]) ?? [] }
        set {
            if newValue.isEmpty { defaults?.removeObject(forKey: breaksKey) } else { defaults?.set(newValue, forKey: breaksKey) }
        }
    }

    static func appendPendingBreakSeconds(_ seconds: Int) {
        pendingBreakSeconds = pendingBreakSeconds + [seconds]
    }

    static func clear() {
        pendingSessionEnd = false
        pendingBreakSeconds = []
    }
}
