import XCTest

@MainActor
final class RepoLensUITests: XCTestCase {
    func testLaunchShowsLibrary() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    func testOpeningRepositorySelectsMapTab() {
        let app = XCUIApplication()
        app.launch()

        let sample = app.buttons["repository-A1B2C3D4-E5F6-7890-ABCD-EF1234567890"]
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        sample.tap()

        let mapTab = app.tabBars.buttons["Map"]
        XCTAssertTrue(mapTab.waitForExistence(timeout: 2))
        XCTAssertTrue(mapTab.isSelected)
        XCTAssertTrue(app.navigationBars.staticTexts["orbits-sample"].exists)

        let towersScreenshot = XCTAttachment(screenshot: app.screenshot())
        towersScreenshot.name = "Weavatrix Towers"
        towersScreenshot.lifetime = .keepAlways
        add(towersScreenshot)

        let graphMode = app.buttons["Graph"]
        XCTAssertTrue(graphMode.waitForExistence(timeout: 2))
        graphMode.tap()
        XCTAssertTrue(graphMode.isSelected)

        let graphScreenshot = XCTAttachment(screenshot: app.screenshot())
        graphScreenshot.name = "Weavatrix Graph"
        graphScreenshot.lifetime = .keepAlways
        add(graphScreenshot)
    }
}
