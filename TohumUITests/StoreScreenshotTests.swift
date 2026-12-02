import XCTest

/// App Store ekran görüntülerini örnek veriyle çeker. Yalnızca `SHOTS_DIR` verildiğinde çalışır:
/// `TEST_RUNNER_SHOTS_DIR=/klasör TEST_RUNNER_SHOTS_LANG=tr xcodebuild test -only-testing:TohumUITests/StoreScreenshotTests ...`
final class StoreScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var directory: URL!
    private var language = "tr"

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["SHOTS_DIR"] else { throw XCTSkip("SHOTS_DIR yok") }
        language = env["SHOTS_LANG"] ?? "tr"
        directory = URL(fileURLWithPath: dir).appendingPathComponent(language)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        let locale = language == "tr" ? "tr_TR" : "en_US"
        app.launchArguments = ["-uiTesting", "-demoData", "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-eveningNudge", "NO", "-ai.provider", "off"]
        app.launch()
    }

    func testCaptureStoreScreenshots() {
        XCTAssertTrue(app.buttons["openQuickLog"].waitForExistence(timeout: 10))
        sleep(1)
        save("1-bugun")

        app.buttons["openQuickLog"].tap()
        sleep(2)
        save("4-su")
        app.swipeDown(velocity: .fast)
        sleep(1)

        openTab(index: 2, identifier: "chart.bar")
        sleep(2)
        save("3-istatistik")

        openTab(index: 1, identifier: "book")
        XCTAssertTrue(app.buttons["openMoodCalendar"].waitForExistence(timeout: 5))
        sleep(1)
        save("2-gunluk")

        app.buttons["openMoodCalendar"].tap()
        // Ayın ilk günlerinde takvim boş görünmesin: dolu olan önceki aya geç.
        if Calendar.current.component(.day, from: Date()) < 15 {
            let previous = app.buttons.matching(NSPredicate(format: "label IN %@", ["Önceki ay", "Previous month"])).firstMatch
            if previous.waitForExistence(timeout: 3) { previous.tap() }
        }
        sleep(2)
        save("5-ruh-hali")
    }

    private func openTab(index: Int, identifier: String) {
        let byIdentifier = app.buttons.matching(identifier: identifier).firstMatch
        if byIdentifier.exists {
            byIdentifier.tap()
        } else {
            app.tabBars.buttons.element(boundBy: index).tap()
        }
    }

    private func save(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
