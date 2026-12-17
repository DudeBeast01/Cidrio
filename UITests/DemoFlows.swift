import XCTest

/// Drives the app against the built-in demo Cider, so CI can see the tab bar
/// collapse and where Search goes. Screenshots are written to `SHOT_DIR`
/// (passed as `TEST_RUNNER_SHOT_DIR`) and also attached to the result bundle.
/// Nothing here asserts on layout: the pictures are the result.
final class DemoFlows: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    func testHomeCollapse() { collapseFlow(tab: "home") }
    func testLibraryCollapse() { collapseFlow(tab: "library") }

    func testSearchTab() {
        let app = launch(tab: "search")
        settle(app)
        shot(app, "search-01-open")
        // Type a term so there are results to scroll.
        let field = app.searchFields.firstMatch
        if field.waitForExistence(timeout: 5) {
            field.tap()
            field.typeText("a")
            sleep(3)
            shot(app, "search-02-typed")
        }
    }

    // MARK: - Flows

    private func collapseFlow(tab: String) {
        let app = launch(tab: tab)
        settle(app)
        shot(app, "\(tab)-01-expanded")

        for _ in 0..<4 {
            app.swipeUp(velocity: .slow)
            usleep(400_000)
        }
        sleep(2)
        shot(app, "\(tab)-02-collapsed")

        for _ in 0..<8 {
            app.swipeDown(velocity: .fast)
        }
        sleep(2)
        shot(app, "\(tab)-03-expanded-again")

        // Tap Search wherever the system put it.
        let candidates = [app.tabBars.buttons["Search"], app.buttons["Search"]]
        if let search = candidates.first(where: { $0.exists }) {
            search.tap()
            sleep(3)
            shot(app, "\(tab)-04-search-tapped")
        } else {
            XCTFail("No Search button found")
            shot(app, "\(tab)-04-no-search-button")
        }
    }

    // MARK: - Helpers

    private func launch(tab: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-demoAutoStart", "YES",
            "-demoTab", tab,
            "-settings.hasOnboarded", "YES",
            "-AppleLanguages", "(en)",
        ]
        app.launch()
        return app
    }

    /// Waits for the tab bar and gives the demo time to load its shelves and artwork.
    private func settle(_ app: XCUIApplication) {
        _ = app.tabBars.firstMatch.waitForExistence(timeout: 30)
        sleep(8)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let screenshot = app.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] {
            let url = URL(fileURLWithPath: dir, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: url.appendingPathComponent("\(name).png"))
        }
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
