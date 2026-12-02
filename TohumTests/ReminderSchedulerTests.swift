import XCTest
import UserNotifications
@testable import Tohum

final class ReminderSchedulerTests: XCTestCase {
    func testIdentifierIsStablePerHabit() {
        let id = UUID()
        XCTAssertEqual(ReminderScheduler.identifier(for: id), ReminderScheduler.identifier(for: id))
        XCTAssertNotEqual(ReminderScheduler.identifier(for: id), ReminderScheduler.identifier(for: UUID()))
    }

    func testRequestRepeatsDailyAtChosenTime() throws {
        let id = UUID()
        let request = ReminderScheduler.makeRequest(habitID: id, name: "Kitap oku", hour: 21, minute: 30)
        XCTAssertEqual(request.identifier, ReminderScheduler.identifier(for: id))
        XCTAssertEqual(request.content.title, "Kitap oku")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 21)
        XCTAssertEqual(trigger.dateComponents.minute, 30)
    }

    func testStaleIdentifiersKeepsWantedAndForeignOnes() {
        let keep = ReminderScheduler.identifier(for: UUID())
        let gone = ReminderScheduler.identifier(for: UUID())
        let stale = ReminderScheduler.staleIdentifiers(pending: [keep, gone, "baska-bir-bildirim"], wanted: [keep])
        XCTAssertEqual(stale, [gone])
    }

    func testWeekdayScheduleGetsOneRequestPerDay() throws {
        let id = UUID()
        let requests = ReminderScheduler.requests(habitID: id, name: "Koşu", hour: 7, minute: 0, schedule: .days(weekdays: [2, 4]))
        XCTAssertEqual(requests.map(\.identifier), [
            ReminderScheduler.identifier(for: id, weekday: 2),
            ReminderScheduler.identifier(for: id, weekday: 4),
        ])
        let trigger = try XCTUnwrap(requests.first?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.weekday, 2)
        XCTAssertEqual(trigger.dateComponents.hour, 7)

        let daily = ReminderScheduler.requests(habitID: id, name: "Koşu", hour: 7, minute: 0, schedule: .weekly(times: 3))
        XCTAssertEqual(daily.map(\.identifier), [ReminderScheduler.identifier(for: id)])
        XCTAssertTrue(ReminderScheduler.allIdentifiers(for: id).contains(ReminderScheduler.identifier(for: id, weekday: 7)))
    }

    private func reminder(_ name: String, _ hour: Int, _ minute: Int, _ weekdays: Set<Int>? = nil) -> ReminderScheduler.Reminder {
        .init(habitID: UUID(), name: name, hour: hour, minute: minute, weekdays: weekdays)
    }

    func testPlanKeepsOneRequestPerHabitWhenUnderBudget() {
        let plan = ReminderScheduler.plan([reminder("A", 8, 0), reminder("B", 9, 0, [2, 4])])
        XCTAssertEqual(plan.count, 3)
        XCTAssertTrue(plan.allSatisfy { $0.content.categoryIdentifier == NotificationActions.category })
    }

    func testPlanNeverExceedsBudget() {
        // 200 alışkanlık, hepsi farklı dakikalarda ve haftanın belirli günlerinde: 1000 istek olurdu.
        let many = (0..<200).map { reminder("H\($0)", 6 + $0 % 16, $0 % 60, [2, 3, 4, 5, 6]) }
        let plan = ReminderScheduler.plan(many)
        XCTAssertLessThanOrEqual(plan.count, ReminderScheduler.budget)
        XCTAssertEqual(Set(plan.map(\.identifier)).count, plan.count)
        // Her alışkanlığın adı bir bildirimde geçer.
        let text = plan.map { $0.content.title + " " + $0.content.body }.joined(separator: " ")
        for index in 0..<200 { XCTAssertTrue(text.contains("H\(index)")) }
    }

    func testPlanGroupsSameTimeFirst() {
        // 60 alışkanlık aynı saatte: tek bildirimde toplanır.
        let same = (0..<60).map { reminder("H\($0)", 9, 0) }
        let plan = ReminderScheduler.plan(same)
        XCTAssertEqual(plan.count, 1)
        XCTAssertTrue(plan[0].identifier.hasPrefix("habit-"))
        XCTAssertEqual((plan[0].trigger as? UNCalendarNotificationTrigger)?.dateComponents.hour, 9)
    }
}
