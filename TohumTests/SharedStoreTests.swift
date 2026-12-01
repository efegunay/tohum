import XCTest
@testable import Tohum

final class SharedStoreTests: XCTestCase {
    func testAppSyncsWithICloud() {
        XCTAssertEqual(SharedStore.mode(arguments: [], environment: [:], isExtension: false), .cloud)
    }

    func testWidgetStaysLocal() {
        XCTAssertEqual(SharedStore.mode(arguments: [], environment: [:], isExtension: true), .local)
    }

    func testUnitTestsNeverTouchICloud() {
        let environment = ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"]
        XCTAssertEqual(SharedStore.mode(arguments: [], environment: environment, isExtension: false), .local)
        XCTAssertEqual(SharedStore.currentMode, .local)
        XCTAssertFalse(SharedStore.isCloudEnabled)
    }

    func testUITestsUseMemory() {
        XCTAssertEqual(SharedStore.mode(arguments: ["-uiTesting"], environment: [:], isExtension: false), .memory)
    }
}
