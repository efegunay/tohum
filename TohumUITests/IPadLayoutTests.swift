import XCTest

/// iPad'de ana ekranları dikey ve yatay dolaşır; her durumun ekran görüntüsünü ekler.
/// iPhone'da atlanır.
final class IPadLayoutTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Yalnızca iPad")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR",
                               "-eveningNudge", "NO", "-ai.provider", "off"]
        app.launch()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testMainScreensInBothOrientations() {
        addHabit("Kitap oku")
        addHabit("Yürüyüş")
        app.buttons["Tamamlandı olarak işaretle"].firstMatch.tap()

        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let suffix = orientation == .portrait ? "dikey" : "yatay"
            openTab("Bugün")
            XCTAssertTrue(app.staticTexts["Kitap oku"].waitForExistence(timeout: 5))
            snapshot("bugun-\(suffix)")
            openTab("Günlük")
            XCTAssertTrue(app.navigationBars["Günlük"].waitForExistence(timeout: 5))
            snapshot("gunluk-\(suffix)")
            openTab("İstatistik")
            XCTAssertTrue(app.navigationBars["İstatistik"].waitForExistence(timeout: 5))
            snapshot("istatistik-\(suffix)")
        }

        openTab("Bugün")
        app.buttons["Alışkanlık ekle"].tap()
        XCTAssertTrue(app.textFields["Alışkanlığın adı"].waitForExistence(timeout: 5))
        snapshot("form-yatay")
        app.buttons["Vazgeç"].tap()
    }

    // MARK: Yardımcılar

    /// Sekme iPad'de üstteki sekme çubuğunda ya da kenar çubuğunda olabilir.
    private func openTab(_ name: String) {
        let candidates = [app.tabBars.buttons[name], app.buttons[name].firstMatch,
                          app.cells[name].firstMatch, app.staticTexts.matching(identifier: name).element(boundBy: 0)]
        for _ in 0..<10 {
            if let tab = candidates.first(where: { $0.exists && $0.isHittable }) {
                tab.tap()
                return
            }
            sleep(1)
        }
        print(app.debugDescription)
        XCTFail("\(name) sekmesi yok")
    }

    private func addHabit(_ name: String) {
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        app.buttons["Ekle"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }

    private func snapshot(_ name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["TOUR_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
