import XCTest

/// İstatistik ekranı en alta kaydırıldığında orada kalmalı, kendiliğinden yukarı atmamalı.
final class StatsScrollTests: XCTestCase {
    func testStatsStaysAtBottomAfterScrolling() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-demoData", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR",
                               "-eveningNudge", "NO", "-ai.provider", "off",
                               // Sağlık içgörüleri açıkken bölüm her göründüğünde veri yeniden yükleniyordu.
                               "-uiTestingHealth", "-healthInsights", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["openQuickLog"].waitForExistence(timeout: 10))
        let statsTab = app.tabBars.buttons["İstatistik"]
        statsTab.exists ? statsTab.tap() : app.buttons["İstatistik"].firstMatch.tap()

        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        // Yavaş yavaş aşağı in, sonra biraz yukarı-aşağı oynat (içgörü bölümü görünüp kaybolsun).
        for _ in 0..<8 { list.swipeUp(velocity: .slow) }
        list.swipeDown(velocity: .slow)
        for _ in 0..<3 { list.swipeUp(velocity: .slow) }
        sleep(2)
        // Son alışkanlığın kartı (örnek veride "İspanyolca çalış") ekranda kalmalı.
        let last = app.staticTexts["İspanyolca çalış"]
        XCTAssertTrue(last.exists && last.isHittable, "Liste en alttan geri kaydı")
        sleep(3)
        XCTAssertTrue(last.exists && last.isHittable, "Liste birkaç saniye sonra geri kaydı")
    }
}
