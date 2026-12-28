import XCTest

final class MathkuUITests: XCTestCase {
    private var app: XCUIApplication!
    private var database: String!

    override func setUp() {
        continueAfterFailure = false
        database = UUID().uuidString.lowercased()
        launch(resetProfile: true)
    }

    private func launch(resetProfile: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        if resetProfile { app.launchArguments.append("--ui-test-reset-profile") }
        app.launchEnvironment["MATHKU_TEST_DB"] = database
        app.launch()
        XCTAssertTrue(app.staticTexts["折线的最短长度"].waitForExistence(timeout: 45))
    }

    private func tap(_ label: String) {
        let element = app.buttons[label]
        for _ in 0..<12 {
            if element.isHittable { break }
            app.swipeDown()
        }
        if !element.isHittable {
            for _ in 0..<12 {
                if element.isHittable { break }
                app.swipeUp()
            }
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(label)")
        XCTAssertTrue(element.isHittable, "Button not hittable: \(label)")
        element.tap()
    }

    private func expectClock(_ value: Int) {
        let clock = app.staticTexts["test.clock"]
        XCTAssertTrue(clock.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "label == %@", "测试时钟：\(value)"), evaluatedWith: clock)
        waitForExpectations(timeout: 10)
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "mathku-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func check(_ text: String) {
        let item = app.staticTexts[text]
        for _ in 0..<8 where !item.exists { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing \(text)")
    }

    func testReviewAndProfileIsolation() {
        tap("复习整题")
        check("正在复习")
        let web = app.webViews.firstMatch
        for name in ["题眼与提示", "推导步骤", "完整解析"] {
            let disclosure = web.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(disclosure.waitForExistence(timeout: 15), "Missing disclosure " + name)
            if name == "完整解析" { disclosure.tap() }
        }
        XCTAssertTrue(web.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "由两点距离公式")).firstMatch.waitForExistence(timeout: 10))
        capture("review")
        let title = app.staticTexts["折线的最短长度"]
        let from = title.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        from.press(forDuration: 0.08, thenDragTo: from.withOffset(CGVector(dx: -180, dy: 0)))
        let status = app.staticTexts["review.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        let receipt = NSPredicate(format: "label == %@", "已记录 · 重来")
        expectation(for: receipt, evaluatedWith: status)
        waitForExpectations(timeout: 10)
        let count = app.staticTexts["review.count"]
        expectation(for: NSPredicate(format: "label == %@", "有效评分：1"), evaluatedWith: count)
        waitForExpectations(timeout: 10)
        tap("复习小问 p2")
        tap("困难")
        check("已记录 · 困难")
        tap("复习解法 解法二（square）")
        tap("测试前台加5秒")
        expectClock(105)
        tap("测试后台")
        tap("测试前台加5秒")
        expectClock(110)
        tap("测试前台")
        tap("测试前台加9秒")
        expectClock(119)
        check("掌握还需 1 秒")
        tap("掌握")
        check("窗口未激活或尚未达到前台 15 秒")
        capture("locked")
        tap("测试前台加1秒")
        expectClock(120)
        check("可判掌握")
        tap("掌握")
        check("已记录 · 掌握")
        check("有效评分：3")
        capture("rated")
        tap("下一张")
        check("正在复习")
        tap("撤销上次评分")
        check("已撤销，继续复习")
        check("有效评分：2")
        capture("undo")
        app.terminate()
        launch()
        check("有效评分：2")
        capture("restart")
        tap("乙")
        check("有效评分：0")
        capture("profile-b")
        tap("甲")
        check("有效评分：2")
        capture("profile-a")
    }
}
