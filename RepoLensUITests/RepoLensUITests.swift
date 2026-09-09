import XCTest

final class RepoLensUITests: XCTestCase {
    func testLaunchShowsLibrary() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }
}
