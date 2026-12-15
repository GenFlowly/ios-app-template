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
        app.buttons["appearance.dark"].tap()
        XCTAssertTrue(app.buttons["appearance.dark"].isSelected)
        app.terminate()
        app.launchArguments = ["-starterSeed", seed, "-starterDefaults", suite] + WalkConfiguration().launchArguments
        app.launch()
        tab(1).tap()
        XCTAssertTrue(app.buttons["settings.appearance"].label.contains("Dark"))
    }

    /// A language chosen in Settings changes every screen at once, Settings itself and the tab bar included, and
    /// Arabic turns the layout right to left.
    func testChoosingALanguageChangesTheAppAtOnce() throws {
        launch(WalkConfiguration())
        tab(1).tap()
        app.buttons["settings.language"].tap()
        app.buttons["languagePicker.fr"].tap()
        XCTAssertTrue(app.buttons["languagePicker.fr"].isSelected)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.language"].label.contains("Langue"), app.buttons["settings.language"].label)
        XCTAssertTrue(app.buttons["settings.language"].label.contains("Français"), app.buttons["settings.language"].label)
        XCTAssertEqual(tab(0).label, "Éléments")
        tab(0).tap()
        XCTAssertTrue(app.navigationBars["Éléments"].waitForExistence(timeout: 5))
        tab(1).tap()

        app.buttons["settings.language"].tap()
        app.buttons["languagePicker.ar"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["الإعدادات"].waitForExistence(timeout: 5))
        let about = app.staticTexts["حول التطبيق"]
        XCTAssertGreaterThan(about.frame.minX, app.frame.midX, "right to left, the About heading starts at the right")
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
                    app.buttons["settings.appearance"].tap()
                    try audit("appearance")
                    app.navigationBars.buttons.element(boundBy: 0).tap()
                    app.buttons["settings.language"].tap()
                    try audit("language")
                    app.navigationBars.buttons.element(boundBy: 0).tap()
                }
                screenshot("starter-\(seed)-\(configuration)")
                app.terminate()
            }
        }
    }
}
