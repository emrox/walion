import XCTest

/// Takes the README screenshots by using the app like a person would: live radio-browser
/// search results and real streams. Run `scripts/screenshots.sh`; it prepares a clean
/// simulator and saves the images to `docs/screenshots`.
@MainActor
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()

    /// Search term, and how the wanted result's name starts. Stations whose logos load
    /// (some servers refuse apps, some logos are SVG, which iOS can't show).
    private let stations = [
        ("SomaFM Groove Salad", "SomaFM Groove Salad (128k MP3)"),
        ("Radio Paradise", "Radio Paradise Main Mix"),
        ("Radio Swiss Jazz", "Radio Swiss Jazz"),
        ("SomaFM Drone Zone", "SomaFM Drone Zone (128k MP3)"),
        ("1LIVE", "1LIVE"),
        ("Radio Swiss Classic", "Radio Swiss Classic"),
        ("SomaFM Secret Agent", "SomaFM Secret Agent (128k MP3)"),
    ]

    func testScreenshots() throws {
        continueAfterFailure = false
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        app.buttons["Radio Channels"].tap()
        for (query, name) in stations {
            app.buttons["Add Channel"].tap()
            search(query)
            tap(startingWith: name)
            closeSearch()
        }

        // Three plays for "Recently Played"; Radio Swiss Jazz last, it sends song titles.
        // A station only counts once it's audible, so wait for each to finish loading.
        for name in ["SomaFM Groove Salad", "1LIVE", "Radio Swiss Jazz"] {
            tap(startingWith: name)
            XCTAssertTrue(app.staticTexts["Loading…"].waitForNonExistence(timeout: 20), "\(name) didn't start")
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn'")).firstMatch.exists,
                           "\(name) failed to play")
            sleep(1)
        }
        waitForSongTitle()
        snapshot("02-channels")

        app.buttons["Add Channel"].tap()
        search("SomaFM")
        _ = element(startingWith: "").waitForExistence(timeout: 15)
        sleep(4)  // logos
        snapshot("03-search")
        closeSearch()

        app.navigationBars.buttons.element(boundBy: 0).tap()  // back to the home screen
        XCTAssertTrue(app.staticTexts["Recently Played"].waitForExistence(timeout: 5))
        waitForSongTitle()
        snapshot("01-home")

        app.buttons["Sleep Timer"].tap()
        XCTAssertTrue(app.buttons["30 Minutes"].waitForExistence(timeout: 5))
        snapshot("04-sleep-timer")
        app.buttons["30 Minutes"].tap()

        app.buttons["Stop"].tap()  // these are real streams
    }

    private func search(_ text: String) {
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text + "\n")  // return: hides the keyboard, keeps the results
    }

    /// While searching, iOS hides the sheet's toolbar; end the search first, then "Done".
    private func closeSearch() {
        let close = app.buttons["close"]
        if close.exists { close.tap() }
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
    }

    private func element(startingWith name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label != 'Radio Channels'", name)).firstMatch
    }

    private func tap(startingWith name: String) {
        let button = element(startingWith: name)
        XCTAssertTrue(button.waitForExistence(timeout: 20), "No \(name)")
        button.tap()
    }

    /// Stations send the song ("Artist - Title") a little after the sound starts.
    private func waitForSongTitle() {
        let title = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' - '")).firstMatch
        if !title.waitForExistence(timeout: 30) { print("No song title arrived; taking the screenshot anyway") }
        sleep(1)
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
