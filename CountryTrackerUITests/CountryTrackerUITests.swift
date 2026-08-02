import XCTest

final class CountryTrackerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testManualOnboardingJourneyNeedsNoAccountOrPermission() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Know your days, wherever you go"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Create account"].exists)
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Your travel history stays yours"].exists)
        XCTAssertTrue(app.staticTexts["No login or sign-up"].exists)
        app.buttons["Continue"].tap()
        app.buttons["Continue with manual tracking"].tap()
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["Basic travel setup"].waitForExistence(timeout: 3))
        app.buttons["Skip setup"].tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No active rules"].exists)
        XCTAssertTrue(app.staticTexts["No travel history yet"].exists)
    }

    @MainActor
    func testSeededDashboardRuleHistoryCalendarAndSettingsJourney() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-onboarded", "-ui-testing-seed"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Schengen 90/180"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["83"].exists)
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Schengen 90/180")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Calculate on"].waitForExistence(timeout: 15))
        app.buttons["BackButton"].tap()
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Sweden"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["Calendar"].tap()
        XCTAssertTrue(app.buttons["Previous month"].exists)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Automatic country detection"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !app.staticTexts["Widget privacy"].exists { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["Widget privacy"].exists)
        XCTAssertTrue(app.staticTexts["Privacy"].exists)
    }

    @MainActor
    func testAddEditAndDeleteTripUpdatesHistory() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-onboarded", "-ui-testing-open-add-trip", "-ui-testing-prefill-trip"]
        app.launch()

        XCTAssertTrue(app.buttons["tripCountryButton"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["tripCountryButton"].label.contains("Sweden"))
        let addTripNavigation = app.navigationBars["Add Trip"]
        for _ in 0..<3 where addTripNavigation.exists {
            app.buttons["Review & Save"].tap()
            _ = addTripNavigation.waitForNonExistence(timeout: 5)
        }
        XCTAssertFalse(addTripNavigation.exists)

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Sweden"].waitForExistence(timeout: 12))
        app.staticTexts["Sweden"].firstMatch.tap()
        let editTrip = app.buttons["Edit trip"]
        for _ in 0..<5 where !editTrip.exists { app.swipeUp() }
        XCTAssertTrue(editTrip.exists)
        editTrip.tap()
        let note = app.textFields["Optional note"]
        XCTAssertTrue(note.waitForExistence(timeout: 3))
        for _ in 0..<6 where note.frame.midY > 700 { app.swipeUp() }
        XCTAssertTrue(note.isHittable)
        note.tap(); note.typeText("UI test note")
        let editTripNavigation = app.navigationBars["Edit Trip"]
        for _ in 0..<3 where editTripNavigation.exists {
            app.buttons["Review & Save"].tap()
            _ = editTripNavigation.waitForNonExistence(timeout: 5)
        }
        XCTAssertFalse(editTripNavigation.exists)
        for _ in 0..<3 where !app.staticTexts["UI test note"].exists { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["UI test note"].waitForExistence(timeout: 5))
        app.buttons["Delete trip"].tap()
        let confirmDelete = app.alerts.buttons["Delete trip"]
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 3))
        confirmDelete.tap()
        XCTAssertTrue(app.buttons["Add a trip"].waitForExistence(timeout: 5))
    }
}
