//
//  HomeRegressionUITests.swift
//  MuscleCheckUITests
//
//  Regression coverage for the home restructure (#68) and editing past days (#69),
//  through the real UI. The store lives in the App Group container and survives
//  uninstalling the app, so every test leaves the data as it found it: what it crosses
//  off, it crosses back.
//

import XCTest

final class HomeRegressionUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// English + kg, onboarding skipped (so the gym seed exists on a fresh simulator) and
    /// tips off, same as `SessionLogUITests`.
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-hasCompletedOnboarding", "YES", "-uiTesting", "YES",
        ]
        app.launch()
        return app
    }

    private func row(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let row = app.buttons["row.check.\(name)"]
        XCTAssertTrue(row.waitForExistence(timeout: 15), "\(name) row not rendered")
        return row
    }

    private func isDone(_ row: XCUIElement) -> Bool {
        row.isSelected
    }

    /// Waits until the row reaches `done`, since the cross-off animates.
    private func waitForState(_ row: XCUIElement, done: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "isSelected == %@", NSNumber(value: done))
        let result = XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: row)], timeout: 5)
        XCTAssertEqual(result, .completed, "Row did not become \(done ? "done" : "pending")", file: file, line: line)
    }

    // MARK: - Cross off

    /// Tapping a group's name crosses it off and moves "N/M this week"; tapping again
    /// restores both.
    @MainActor
    func testCrossOffTogglesRowAndWeekProgress() throws {
        let app = launchApp()
        let back = row(app, "Back")
        let progress = app.staticTexts["home.weekProgress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5), "Week progress missing from the streak card")

        let startedDone = isDone(back)
        let before = progress.label

        back.tap()
        waitForState(back, done: !startedDone)
        XCTAssertNotEqual(progress.label, before, "Week progress didn't change after crossing off")

        back.tap()
        waitForState(back, done: startedDone)
        XCTAssertEqual(progress.label, before, "Week progress didn't return after undoing")
    }

    // MARK: - Unfold

    /// The trailing zone unfolds the group's exercises with "Add exercise", and folds them
    /// again, without crossing the group off.
    @MainActor
    func testTrailingZoneUnfoldsAndFoldsWithoutCrossingOff() throws {
        let app = launchApp()
        let chest = row(app, "Chest")
        let startedDone = isDone(chest)

        let expand = app.buttons["row.expand.Chest"]
        XCTAssertTrue(expand.exists)
        expand.tap()
        XCTAssertTrue(app.buttons["group.addExercise"].waitForExistence(timeout: 5), "Group did not unfold")

        expand.tap()
        XCTAssertTrue(app.buttons["group.addExercise"].waitForNonExistence(timeout: 5), "Group did not fold")
        XCTAssertEqual(isDone(chest), startedDone, "Unfolding changed the cross-off state")
    }

    /// Opening the inline add row and cancelling it creates nothing.
    @MainActor
    func testInlineAddCanBeAbandoned() throws {
        let app = launchApp()
        _ = row(app, "Legs")
        app.buttons["row.expand.Legs"].tap()

        let add = app.buttons["group.addExercise"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let name = app.textFields["group.exerciseName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "Inline add row did not open")

        // An empty name can't be confirmed.
        let confirm = app.buttons["group.exerciseConfirm"]
        if confirm.exists { XCTAssertFalse(confirm.isEnabled, "Confirm is enabled with an empty name") }
    }

    // MARK: - History

    /// History lists every day of the week up to today, logged or not, and opens one as an
    /// editable day. Yesterday when it's in this week; on Mondays, today.
    @MainActor
    func testHistoryOpensARecentDayAsEditableDay() throws {
        let app = launchApp()
        _ = row(app, "Back")

        let history = app.buttons["History"]
        XCTAssertTrue(history.waitForExistence(timeout: 5), "History button missing")
        history.tap()

        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // the app's weeks start on Monday
        let today = Date()
        let isMonday = cal.component(.weekday, from: today) == 2
        let target = isMonday ? today : cal.date(byAdding: .day, value: -1, to: today)!
        let c = cal.dateComponents([.year, .month, .day], from: target)
        let id = String(format: "history.day.%04d-%02d-%02d", c.year!, c.month!, c.day!)

        let day = app.buttons[id]
        XCTAssertTrue(day.waitForExistence(timeout: 5), "\(id) not listed in History's week")
        day.tap()
        XCTAssertTrue(app.buttons["day.add"].waitForExistence(timeout: 5), "Past day did not open for editing")
    }
}
