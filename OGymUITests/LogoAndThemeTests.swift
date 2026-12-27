import XCTest

/// Proklikne to, co ze screenshotů poznat nejde: přepínač režimu, točení kotouče a posouvání stránky přes něj.
final class LogoAndThemeTests: XCTestCase {
    @MainActor
    func testLogoAndTheme() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-screen", "home", "-AppleLanguages", "(cs)", "-AppleLocale", "cs_CZ"]
        app.launch()

        let theme = app.descendants(matching: .any)["theme"].firstMatch
        XCTAssertTrue(theme.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1.5)
        let first = theme.value as? String
        theme.tap()
        Thread.sleep(forTimeInterval: 1.8)
        XCTAssertNotEqual(theme.value as? String, first, "přepínač nepřepnul")

        func at(_ x: Double, _ y: Double) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        let heading = app.staticTexts["3 tréninky v prosinci"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        let y = heading.frame.minY

        at(0.25, 0.2).press(forDuration: 0.03, thenDragTo: at(0.85, 0.22), withVelocity: .fast, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 3.5)
        XCTAssertEqual(heading.frame.minY, y, accuracy: 2, "vodorovný tah posunul stránku")

        at(0.5, 0.5).press(forDuration: 0.03, thenDragTo: at(0.5, 0.25), withVelocity: .default, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(heading.frame.minY, y - 40, "svislý tah přes kotouč stránku neposunul")
        at(0.5, 0.35).press(forDuration: 0.03, thenDragTo: at(0.5, 0.75), withVelocity: .default, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)

        theme.tap()
        Thread.sleep(forTimeInterval: 1.8)
        XCTAssertEqual(theme.value as? String, first, "přepínač se nevrátil")

        app.buttons["Ukázat kartu na vstup"].firstMatch.tap()
        let enter = app.buttons["Zkusit vstup"].firstMatch
        XCTAssertTrue(enter.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        enter.tap()
        let done = app.buttons["Hotovo"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        done.tap()
        Thread.sleep(forTimeInterval: 2)

        app.tabBars.buttons["Permanentky"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Roční'")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
    }
}
