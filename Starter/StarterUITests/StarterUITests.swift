import UITestKit
import XCTest

/// The app's flows, and Apple's accessibility audit on every screen in every configuration of the walk.
final class StarterUITests: AuditedUITestCase {
    private var seed = "sample"
    private let suite = "uitest-\(UUID().uuidString)"

    override var baseLaunchArguments: [String] {
        ["-starterSeed", seed, "-starterDefaults", suite, "-starterReset", "-starterNow", "2026-03-01T09:00:00Z"]
    }

    private func tab(_ index: Int) -> XCUIElement { app.tabBars.buttons.element(boundBy: index) }

    /// The audit reports the test-crash row's Dynamic Type as "partially unsupported" when its label wraps (French,
    /// for one), yet at the largest size the whole label scales and wraps onto two lines with nothing cut.
    override func isAllowed(_ finding: AuditFinding) -> Bool {
        finding.kind == .dynamicType && finding.identifier == "settings.testCrash"
    }

    func testAddingOpeningAndDeletingAnItem() throws {
        seed = "empty"
        launch(WalkConfiguration())
        XCTAssertTrue(app.descendants(matching: .any)["items.empty"].waitForExistence(timeout: 10))
        app.buttons["items.add"].tap()
        let row = app.buttons["user.items.row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["items.count"].label, "1 item")
        row.tap()
        XCTAssertTrue(app.staticTexts["user.detail.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["user.detail.title"].label, "New item")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        row.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["items.empty"].waitForExistence(timeout: 5))
    }

    func testChoosingDarkAppearanceSticks() throws {
        launch(WalkConfiguration())
        tab(1).tap()
        app.buttons["settings.appearance"].tap()
        app.buttons["Dark"].tap()
        app.terminate()
        app.launchArguments = ["-starterSeed", seed, "-starterDefaults", suite] + WalkConfiguration().launchArguments
        app.launch()
        tab(1).tap()
        XCTAssertTrue(app.buttons["settings.appearance"].label.contains("Dark"))
    }

    func testAboutShowsVersionBuildAndStage() throws {
        launch(WalkConfiguration())
        tab(1).tap()
        // Each About row is one accessibility element: the label, and the value read after it.
        let stage = app.descendants(matching: .any).matching(identifier: "about.stage")
        XCTAssertTrue(stage.firstMatch.waitForExistence(timeout: 5))
        let read = stage.allElementsBoundByIndex.map { "\($0.label) \($0.value as? String ?? "")" }
        XCTAssertTrue(read.contains { $0.contains("Local") }, "\(read)")
        XCTAssertTrue(app.descendants(matching: .any)["about.version"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["about.build"].exists)
        XCTAssertTrue(app.buttons["settings.testCrash"].exists, "every stage but production offers a test crash")
    }

    func testEveryScreenPassesTheAuditInEveryConfiguration() throws {
        for configuration in WalkMatrix.standard() {
            for seed in ["sample", "empty"] {
                self.seed = seed
                launch(configuration)
                XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
                try audit("items-\(seed)")
                if seed == "sample" {
                    app.buttons["user.items.row"].firstMatch.tap()
                    try audit("item-detail")
                    app.navigationBars.buttons.element(boundBy: 0).tap()
                    tab(1).tap()
                    try audit("settings")
                }
                screenshot("starter-\(seed)-\(configuration)")
                app.terminate()
            }
        }
    }
}
