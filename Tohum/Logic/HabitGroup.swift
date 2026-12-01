import Foundation

/// Bugün ekranındaki bir bölüm: günün bir kısmı ve o kısma ait alışkanlıklar.
struct HabitGroup: Identifiable {
    /// nil: belirli bir bölümü olmayan alışkanlıklar.
    let part: DayPart?
    let habits: [Habit]

    var id: String { part?.rawValue ?? "any" }

    /// Hiçbir alışkanlığa bölüm verilmediyse tek grup döner (ekran eskisi gibi düz liste kalır).
    static func make(_ habits: [Habit]) -> [HabitGroup] {
        guard habits.contains(where: { $0.dayPart != nil }) else {
            return [HabitGroup(part: nil, habits: habits)]
        }
        var result = DayPart.allCases.compactMap { part -> HabitGroup? in
            let matching = habits.filter { $0.dayPart == part }
            return matching.isEmpty ? nil : HabitGroup(part: part, habits: matching)
        }
        let rest = habits.filter { $0.dayPart == nil }
        if !rest.isEmpty { result.append(HabitGroup(part: nil, habits: rest)) }
        return result
    }
}

/// Sırayla yapılan bir rutin: bir bölümün henüz yapılmamış alışkanlıkları.
struct RoutineRun: Identifiable {
    let id = UUID()
    let title: String
    let habits: [Habit]

    /// Rutine giren alışkanlıklar: bugün yapılmamış, atlanmamış ve bırakma türünde olmayanlar.
    static func pending(_ habits: [Habit], now: Date = Date()) -> [Habit] {
        habits.filter { $0.kind != .quit && !HabitActions.isDone($0, on: now) && !HabitActions.isSkipped($0, on: now) }
    }
}
