import XCTest
@testable import Tohum

final class SharedHabitsTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func day(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func mark(_ day: Int, _ user: String, habit: String = "h1") -> SharedMark {
        SharedMark(habitID: habit, day: String(format: "2026-12-%02d", day), userID: user, person: user.capitalized)
    }

    func testDayKeyAndMarkName() {
        XCTAssertEqual(SharedMath.dayKey(day(2, hour: 23), calendar: calendar), "2026-12-02")
        XCTAssertEqual(SharedMath.markName(habitID: "h1", day: "2026-12-02", userID: "_u"), "mark|h1|2026-12-02|_u")
        XCTAssertEqual(SharedMath.recentDays(3, endingAt: day(2), calendar: calendar), ["2026-12-02", "2026-12-01", "2026-11-30"])
    }

    func testStatusesPutMeFirstAndCountWeek() {
        let marks = [mark(10, "ebru"), mark(9, "ebru"), mark(1, "ebru"), mark(10, "efe"), mark(10, "efe", habit: "h2")]
        let statuses = SharedMath.statuses(habitID: "h1", marks: marks, me: ("efe", "Efe"), today: day(10), calendar: calendar)
        XCTAssertEqual(statuses.map(\.person), ["Efe", "Ebru"])
        XCTAssertEqual(statuses.map(\.weekCount), [1, 2])
        XCTAssertTrue(SharedMath.everyoneDone(statuses))
    }

    func testIAmListedEvenWithoutMarks() {
        let statuses = SharedMath.statuses(habitID: "h1", marks: [mark(10, "ebru")], me: ("efe", "Efe"), today: day(10), calendar: calendar)
        XCTAssertEqual(statuses.count, 2)
        XCTAssertEqual(statuses[0], .init(userID: "efe", person: "Efe", doneToday: false, weekCount: 0, isMe: true))
        XCTAssertFalse(SharedMath.everyoneDone(statuses))
        // Tek kişiyken "birlikte" denmez.
        let alone = SharedMath.statuses(habitID: "h1", marks: [mark(10, "efe")], me: ("efe", "Efe"), today: day(10), calendar: calendar)
        XCTAssertFalse(SharedMath.everyoneDone(alone))
    }

    func testTogetherStreakCountsDaysBothDid() {
        let both: Set<String> = ["efe", "ebru"]
        var marks = [8, 9, 10].flatMap { [mark($0, "efe"), mark($0, "ebru")] }
        XCTAssertEqual(SharedMath.togetherStreak(habitID: "h1", marks: marks, userIDs: both, today: day(10), calendar: calendar), 3)
        // Bugün henüz yapılmadıysa seri dünden sayılır.
        XCTAssertEqual(SharedMath.togetherStreak(habitID: "h1", marks: marks, userIDs: both, today: day(11), calendar: calendar), 3)
        // Arada birinin eksik olduğu gün seriyi keser.
        marks.removeAll { $0 == mark(9, "ebru") }
        XCTAssertEqual(SharedMath.togetherStreak(habitID: "h1", marks: marks, userIDs: both, today: day(10), calendar: calendar), 1)
        XCTAssertEqual(SharedMath.togetherStreak(habitID: "h1", marks: marks, userIDs: ["efe"], today: day(10), calendar: calendar), 0)
    }

    @MainActor
    func testStoreAddToggleAndDeleteWithMemoryBackend() async {
        let store = SharedHabitsStore(backend: MemorySharedBackend())
        await store.refresh()
        XCTAssertTrue(store.snapshot.habits.isEmpty)
        await store.add(name: "Akşam yürüyüşü", icon: "figure.walk")
        let habit = try? XCTUnwrap(store.snapshot.habits.first)
        guard let habit else { return }
        XCTAssertEqual(habit.name, "Akşam yürüyüşü")
        XCTAssertFalse(SharedMath.everyoneDone(store.statuses(for: habit)))
        await store.toggleToday(habit)
        XCTAssertTrue(SharedMath.everyoneDone(store.statuses(for: habit)))
        await store.toggleToday(habit)
        XCTAssertFalse(SharedMath.everyoneDone(store.statuses(for: habit)))
        await store.delete(habit)
        XCTAssertTrue(store.snapshot.habits.isEmpty)
        XCTAssertTrue(store.snapshot.marks.isEmpty)
        XCTAssertNil(store.errorMessage)
    }
}
