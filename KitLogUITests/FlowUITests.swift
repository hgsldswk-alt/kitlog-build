import XCTest

final class FlowUITests: XCTestCase {
    @MainActor func testChineseScreens() { capture("zh-Hans", "zh_CN") }
    @MainActor func testEnglishScreens() { capture("en", "en_US") }
    @MainActor func testJapaneseScreens() { capture("ja", "ja_JP") }

    @MainActor private func launch(_ language: String, _ locale: String, _ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-KitLogScreenshots", "YES", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", locale] + extra
        app.launch()
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        let item = app.descendants(matching: .any).matching(identifier: id).firstMatch
        for _ in 0..<4 {
            if item.waitForExistence(timeout: 1.5) && item.isHittable { return item }
            app.swipeUp()
        }
        XCTAssertTrue(item.waitForExistence(timeout: 5), id)
        return item
    }

    @MainActor private func tap(_ id: String, _ app: XCUIApplication) {
        let item = find(id, app)
        let ready = NSPredicate(format: "exists == true AND isEnabled == true AND isHittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed, id)
        item.tap()
    }

    @MainActor private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    @MainActor private func addFixture(_ app: XCUIApplication) {
        tap("bench.quick", app)
        tap("fixture.photo", app)
        let preview = app.descendants(matching: .any).matching(identifier: "fixture.photo").firstMatch
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: preview)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 6), .completed)
    }

    @MainActor private func capture(_ language: String, _ locale: String) {
        let app = launch(language, locale)
        defer { app.terminate() }
        func shot(_ page: String) {
            XCTAssertFalse(app.alerts.firstMatch.exists)
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "store-\(language)-\(page)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let name = ["zh-Hans": "模型进度本", "en": "KitLog", "ja": "模型進捗ノート"][language]!
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 12))
        XCTAssertTrue(find("bench.count", app).label.contains("6"))
        shot("01-bench")

        addFixture(app)
        XCTAssertTrue(find("bench.count", app).label.contains("7"))
        _ = find("log.undo", app)
        shot("02-saved")
        tap("log.details", app)
        let memo = find("entry.memo", app)
        XCTAssertTrue(find("entry.save", app).isEnabled)
        shot("03-entry")
        memo.tap()
        memo.typeText("Finish")
        tap("entry.save", app)
        XCTAssertTrue(find("bench.count", app).label.contains("7"))
        tap("bench.journal", app)
        XCTAssertTrue(find("journal.entry", app).label.localizedCaseInsensitiveContains("Finish"))
        shot("04-timeline")
        back(app)

        tap("bench.compare", app)
        _ = find("compare.part", app)
        shot("05-compare")
        tap("compare.export", app)
        XCTAssertTrue(find("export.share", app).isEnabled)
        shot("06-share")
        back(app)
        _ = find("compare.part", app)
        back(app)

        tap("bench.checklist", app)
        let step = find("steps.pending", app)
        let label = step.label
        step.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "steps.checked", label))
            .firstMatch.waitForExistence(timeout: 5))
        shot("07-checklist")
        tap("steps.library", app)
        _ = find("tech.done", app)
        shot("08-techniques")
        tap("tech.done", app)
        _ = find("steps.library", app)
        back(app)

        tap("root.shelf", app)
        _ = find("shelf.new", app)
        shot("09-shelf")
        back(app)
        tap("root.stats", app)
        _ = find("stats.total", app)
        shot("10-stats")
        back(app)
        tap("root.backup", app)
        XCTAssertTrue(find("backup.summary", app).label.contains("7"))
        shot("11-backup")
        back(app)
        tap("bench.reminder", app)
        _ = find("reminder.save", app)
        shot("12-reminder")
    }

    @MainActor func testDaily() {
        let app = launch("zh-Hans", "zh_CN", ["-two"])
        defer { app.terminate() }
        XCTAssertEqual(find("bench.count", app).label, "2 条记录")
        addFixture(app)
        XCTAssertEqual(find("bench.count", app).label, "3 条记录")
    }

    @MainActor func testLoad() {
        let app = launch("zh-Hans", "zh_CN")
        defer { app.terminate() }
        XCTAssertEqual(find("bench.count", app).label, "6 条记录")
        addFixture(app)
        XCTAssertEqual(find("bench.count", app).label, "7 条记录")
        tap("bench.compare", app)
        XCTAssertTrue(app.staticTexts["5 张照片"].waitForExistence(timeout: 5))
    }

    @MainActor func testRecover() {
        let app = launch("zh-Hans", "zh_CN", ["-three"])
        defer { app.terminate() }
        let plan = find("bench.plan", app).label
        XCTAssertEqual(find("bench.count", app).label, "3 条记录")
        addFixture(app)
        XCTAssertEqual(find("bench.count", app).label, "4 条记录")
        tap("log.undo", app)
        XCTAssertEqual(find("bench.count", app).label, "3 条记录")
        XCTAssertEqual(find("bench.plan", app).label, plan)
        XCTAssertFalse(app.buttons["log.undo"].exists)
    }

    @MainActor func testCreateKitAndPlan() {
        let app = launch("en", "en_US")
        defer { app.terminate() }
        tap("root.shelf", app)
        tap("shelf.new", app)
        let name = find("kit.name", app)
        name.tap()
        name.typeText("Tern")
        tap("kit.save", app)
        XCTAssertTrue(find("bench.kit", app).label.contains("Tern"))
        addFixture(app)
        tap("bench.plan", app)
        let field = find("entry.plan", app)
        field.tap()
        field.typeText("Prime")
        tap("entry.save", app)
        XCTAssertTrue(find("bench.plan", app).label.contains("Prime"))
        XCTAssertTrue(find("bench.count", app).label.contains("1"))
    }
}
