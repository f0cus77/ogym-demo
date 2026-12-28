import XCTest

/// Proklikne to, co ze screenshotů poznat nejde: přepínač režimu, točení kotouče a posouvání stránky přes něj.
final class LogoAndThemeTests: XCTestCase {
    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-screen", "home", "-AppleLanguages", "(cs)", "-AppleLocale", "cs_CZ"] + extra
        app.launch()
        return app
    }

    /// Přelití režimu zpomalené, ať je na videu vidět po snímcích.
    @MainActor
    func testSlowTheme() {
        let app = launch(["-ogym.pomalu", "8"])
        let theme = app.descendants(matching: .any)["theme"].firstMatch
        XCTAssertTrue(theme.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 8)
        theme.tap()
        Thread.sleep(forTimeInterval: 9)
        theme.tap()
        Thread.sleep(forTimeInterval: 9)
    }

    /// Zápis vstupu zpomalený: dílek má zapadnout plynule a nesmí se znovu objevit.
    @MainActor
    func testSlowEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-screen", "card", "-ogym.vzhled", "light", "-ogym.pomalu", "8", "-AppleLanguages", "(cs)", "-AppleLocale", "cs_CZ"]
        app.launch()
        let enter = app.buttons["Zkusit vstup"].firstMatch
        XCTAssertTrue(enter.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 12)
        enter.tap()
        XCTAssertTrue(app.buttons["Hotovo"].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 9)
    }

    /// Tab bar musí mít na všech záložkách stejnou šířku i místo a pruh nad ním otevřít kartu.
    @MainActor
    func testTabBarStays() {
        continueAfterFailure = true
        let app = launch()
        let names = ["Domů", "Permanentky", "Jídlo"]
        func tab(_ name: String) -> XCUIElement { app.tabBars.buttons[name].firstMatch }
        XCTAssertTrue(tab("Domů").waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 2)
        let start = names.map { tab($0).frame }
        for name in ["Permanentky", "Jídlo", "Domů", "Jídlo", "Permanentky", "Domů"] {
            tab(name).tap()
            Thread.sleep(forTimeInterval: 1.2)
            let now = names.map { tab($0).frame }
            print("LISTA \(name): " + now.map { "\(Int($0.minX))-\(Int($0.maxX))" }.joined(separator: " "))
            for (a, b) in zip(start, now) {
                XCTAssertEqual(a.minX, b.minX, accuracy: 1, "lišta na \(name) poskočila")
                XCTAssertEqual(a.width, b.width, accuracy: 1, "lišta na \(name) změnila šířku")
                XCTAssertEqual(a.minY, b.minY, accuracy: 1, "lišta na \(name) změnila výšku")
            }
        }
        for name in ["Permanentky", "Jídlo"] {
            tab(name).tap()
            let bar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Karta na vstup'")).firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 5), "na \(name) chybí pruh s kartou")
            bar.tap()
            XCTAssertTrue(app.buttons["Zkusit vstup"].firstMatch.waitForExistence(timeout: 5), "pruh na \(name) neotevřel kartu")
            Thread.sleep(forTimeInterval: 1)
            app.buttons["Zavřít"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    @MainActor
    func testLogoAndTheme() {
        continueAfterFailure = true
        let app = launch()

        let theme = app.descendants(matching: .any)["theme"].firstMatch
        XCTAssertTrue(theme.waitForExistence(timeout: 60))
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

        /// Potáhne nahoru, vrátí, o kolik se stránka posunula, a vrátí ji zpátky.
        func scrolled(from fy: Double) -> CGFloat {
            at(0.5, fy).press(forDuration: 0.05, thenDragTo: at(0.5, fy - 0.25), withVelocity: 500, thenHoldForDuration: 0.1)
            Thread.sleep(forTimeInterval: 1.2)
            let moved = y - heading.frame.minY
            at(0.5, 0.62).press(forDuration: 0.05, thenDragTo: at(0.5, 0.85), withVelocity: 500, thenHoldForDuration: 0.1)
            Thread.sleep(forTimeInterval: 1.5)
            return moved
        }
        let beside = scrolled(from: 0.8)
        let over = scrolled(from: 0.5)
        print("POSUN mimo kotouč \(beside), přes kotouč \(over)")
        XCTAssertGreaterThan(beside, 30, "stránka se neposouvá ani mimo kotouč")
        XCTAssertGreaterThan(over, 30, "svislý tah přes kotouč stránku neposunul")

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
