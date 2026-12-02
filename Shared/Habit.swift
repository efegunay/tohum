import Foundation
import SwiftData

/// How often a habit should be done.
enum HabitFrequency: String, Codable, CaseIterable {
    case daily
    case timesPerWeek
}

/// Where a log entry came from.
enum LogSource: String, Codable {
    case manual, widget, watch, healthKit
    /// Not a completion: the day was skipped on purpose and must not break the streak.
    case skipped
    /// Not a completion: a counted habit that has not reached its daily target yet.
    case partial
    /// Not a completion: a slip on a quit habit; resets its counter.
    case slip
}

// CloudKit rules followed in every model below: every stored property has a
// default value or is optional, relationships are optional, and there are no
// unique constraints. Changing this later is painful, so keep to it.

@Model
final class Habit {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "leaf"          // SF Symbol name
    var colorName: String = "green"
    var frequencyRaw: String = HabitFrequency.daily.rawValue
    var timesPerWeek: Int = 7
    /// Bit mask of scheduled weekdays (bit 0 = Sunday ... bit 6 = Saturday). 0 means every day.
    var weekdaysMask: Int = 0
    /// HabitKind raw value: check, count or quit. Empty means check.
    var kindRaw: String = ""
    /// DayPart raw value: morning, noon, evening. Empty means any time.
    var dayPartRaw: String = ""
    /// HKWorkoutActivityType raw value a workout habit is limited to. 0 means any workout.
    var workoutTypeRaw: Int = 0
    /// Time window (minutes since midnight) a workout must start in. -1 means no limit.
    var windowStartMinute: Int = -1
    var windowEndMinute: Int = -1
    /// Numeric target per day (e.g. 20 pages). 1 means a simple check-off.
    var targetValue: Double = 1
    var unit: String = ""
    var reminderHour: Int?
    var reminderMinute: Int?
    var healthKitTypeIdentifier: String?
    /// Timed goal ("20 times in 30 days"). 0 means no goal.
    var goalTarget: Int = 0
    var goalDays: Int = 0
    var goalStartedAt: Date?
    /// Set when the current goal was reached (a badge was awarded for it).
    var goalReachedAt: Date?
    /// Number of goals reached so far.
    var badgeCount: Int = 0
    var isArchived: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog]? = []

    init(name: String, icon: String = "leaf", colorName: String = "green") {
        self.name = name
        self.icon = icon
        self.colorName = colorName
    }

    var frequency: HabitFrequency {
        get { HabitFrequency(rawValue: frequencyRaw) ?? .daily }
        set { frequencyRaw = newValue.rawValue }
    }
}

@Model
final class HabitLog {
    var id: UUID = UUID()
    /// Start of the local day this log belongs to.
    var day: Date = Date()
    var value: Double = 1
    var sourceRaw: String = LogSource.manual.rawValue
    var createdAt: Date = Date()
    var habit: Habit?

    init(habit: Habit, day: Date, value: Double = 1, source: LogSource = .manual) {
        self.habit = habit
        self.day = Calendar.current.startOfDay(for: day)
        self.value = value
        self.sourceRaw = source.rawValue
    }
}

@Model
final class JournalEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var mood: String = ""
    var prompt: String = ""
    var text: String = ""
    var aiComment: String?

    init(date: Date = Date(), mood: String = "") {
        self.date = date
        self.mood = mood
    }
}
