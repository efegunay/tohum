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
}
