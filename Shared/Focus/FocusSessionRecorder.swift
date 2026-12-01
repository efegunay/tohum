import Foundation
import SwiftData

/// Biten bir odak oturumunu kaydeder ve "Tamamladım" denildiyse alışkanlığı bugün için işaretler.
enum FocusSessionRecorder {
    @discardableResult
    static func save(
        habit: Habit,
        startedAt: Date,
        endedAt: Date,
        timer: FocusTimerState,
        breakSeconds: [Int],
        completed: Bool,
        note: String = "",
        in context: ModelContext
    ) -> FocusSession {
        let session = FocusSession(
            habitID: habit.id,
            startedAt: startedAt,
            plannedMinutes: timer.isStopwatch ? 0 : timer.totalSeconds / 60
        )
        session.endedAt = endedAt
        session.actualMinutes = FocusSession.minutes(fromSeconds: timer.workedSeconds)
        session.completed = completed
        session.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        session.breakCount = breakSeconds.count
        session.breakMinutes = Int((Double(breakSeconds.reduce(0, +)) / 60).rounded())
        context.insert(session)

        // Zaten işaretliyse dokunulmaz; toggleToday işareti kaldırırdı.
        if completed, !HabitActions.isDone(habit, on: endedAt) {
            HabitActions.toggleToday(habit, in: context, now: endedAt)
        } else {
            try? context.save()
        }
        return session
    }
}
