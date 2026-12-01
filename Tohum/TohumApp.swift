import SwiftUI
import SwiftData

@main
struct TohumApp: App {
    var body: some Scene {
        WindowGroup {
            TodayView()
        }
        // Veriler şimdilik yalnızca telefonda. iCloud senkronu Faz 1'de açılacak;
        // modeller buna hazır yazıldı (bkz. Models/Habit.swift).
        .modelContainer(for: [Habit.self, HabitLog.self, JournalEntry.self])
    }
}
