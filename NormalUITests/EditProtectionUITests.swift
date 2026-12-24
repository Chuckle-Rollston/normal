import XCTest

final class EditProtectionUITests: XCTestCase {
    private let timeout: TimeInterval = 20

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestMode", "-uiTestSkipOnboarding"] + extra
        app.launch()
        return app
    }

    private func launchRequireKey(_ extra: [String] = []) -> XCUIApplication {
        launch(["-uiTestEditProtection", "requireKey"] + extra)
    }

    private func require(_ element: XCUIElement, _ message: String) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message)
    }

    func testEditProtectionDefaultsToUnblockAllAndListsItFirst() {
        let app = launch(["-uiTestStartBlocked"])

        app.buttons["nav.settings"].tap()
        let link = app.buttons["settings.editProtectionLink"]
        require(link, "General settings should have an Edit Protection drill-down")
        link.tap()

        let unblockAllRow = app.buttons["settings.editProtection.unblockAll"]
        let requireKeyRow = app.buttons["settings.editProtection.requireKey"]
        require(unblockAllRow, "Edit Protection should list When All Apps Unblocked")
        require(requireKeyRow, "Edit Protection should list With a Key")
        XCTAssertLessThan(
            unblockAllRow.frame.minY,
            requireKeyRow.frame.minY,
            "When All Apps Unblocked must be the first option"
        )
        XCTAssertTrue(unblockAllRow.isSelected, "When All Apps Unblocked should be selected by default")
        XCTAssertFalse(requireKeyRow.isSelected)
        XCTAssertFalse(app.buttons["editProtection.defaultDuration"].exists)

        requireKeyRow.tap()
        require(
            app.buttons["editProtection.defaultDuration"],
            "Switching to With a Key should reveal unblocking defaults without prompting for a key"
        )
    }

    func testDowngradingEditProtectionToUnblockAllRequiresKeyAndEndsActiveSession() {
        let app = launchRequireKey(["-uiTestStartBlocked"])

        app.buttons["nav.settings"].tap()
        let emergencyTab = app.tabBars.buttons["Emergency"]
        require(emergencyTab, "Settings should have an Emergency tab")
        emergencyTab.tap()

        app.buttons["emergency.unblockButton"].tap()
        app.alerts.buttons["Unblock All Apps"].tap()
        app.alerts.buttons["OK"].tap()

        let generalTab = app.tabBars.buttons["General"]
        require(generalTab, "Settings should have a General tab")
        generalTab.tap()

        let link = app.buttons["settings.editProtectionLink"]
        require(link, "General settings should have an Edit Protection drill-down")
        link.tap()

        let unblockAllRow = app.buttons["settings.editProtection.unblockAll"]
        let requireKeyRow = app.buttons["settings.editProtection.requireKey"]
        require(unblockAllRow, "Edit Protection should list When All Apps Unblocked")
        unblockAllRow.tap()
        XCTAssertTrue(
            app.buttons["editProtection.defaultDuration"].waitForNonExistence(timeout: timeout),
            "Active edit session from Emergency Unblock should allow downgrading without a key prompt"
        )

        requireKeyRow.tap()
        require(
            app.buttons["editProtection.defaultDuration"],
            "Switching back to With a Key should reveal defaults"
        )

        app.navigationBars.buttons.element(boundBy: 0).tap()
        require(app.buttons["Close"], "Returning to General settings should show Close")
        app.buttons["Close"].tap()
        XCTAssertFalse(
            app.buttons["editProtection.blockButton"].exists,
            "Switching edit protection modes must end any prior active edit session"
        )

        app.buttons["nav.settings"].tap()
        require(link, "General settings should show Edit Protection")
        link.tap()

        require(unblockAllRow, "Edit Protection should list When All Apps Unblocked")
        unblockAllRow.tap()

        let keyRow = app.buttons["keySelect.row.QR"]
        require(keyRow, "Downgrading edit protection without an active session must require a global key")
        XCTAssertFalse(app.buttons["keySelect.blockWithoutKey"].exists, "Downgrading must not offer a bypass")
        keyRow.tap()

        XCTAssertTrue(
            app.buttons["editProtection.defaultDuration"].waitForNonExistence(timeout: timeout),
            "Switching to When All Apps Unblocked should hide key unblocking defaults"
        )
    }
}
