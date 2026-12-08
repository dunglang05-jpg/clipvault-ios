import XCTest
import UIKit

/// Walks through the app and takes screenshots for the user. Runs only when DEMO=1
/// (passed as TEST_RUNNER_DEMO=1 to xcodebuild).
final class DemoTests: XCTestCase {
    var app: XCUIApplication!
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DEMO"] == "1", "demo only")
        continueAfterFailure = true
        app = XCUIApplication()
    }

    private let seed = [
        "Cảm ơn anh, em nhận được hàng rồi ạ!",
        "https://shopee.vn/product/123456789",
        "Số tài khoản: 0123456789 - Vietcombank - NGUYEN VAN A",
        "Địa chỉ giao hàng: 25 Nguyễn Huệ, Quận 1, TP.HCM",
        "Hẹn 7h tối thứ 6 ở quán cà phê nhé",
    ]

    private func shot(_ name: String) {
        sleep(1)
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        if let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] {
            try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    private func allowPaste() {
        var wait: TimeInterval = 8
        var n = 0
        while springboard.alerts.firstMatch.waitForExistence(timeout: wait), n < 4 {
            let alert = springboard.alerts.firstMatch
            if n == 0 { shot("02b-hoi-cho-phep-dan") }
            let allow = alert.buttons.matching(NSPredicate(format: "label ==[c] 'Allow Paste' OR label BEGINSWITH[c] 'Allow'")).firstMatch
            if allow.exists { allow.tap() } else { alert.buttons.element(boundBy: 1).tap() }
            n += 1
            wait = 3
            sleep(1)
        }
    }

    func testDemo() {
        app.launchArguments = ["-uiTesting", "-reset", "-skipCapture", "-liveCapture"]
        app.launchEnvironment["UITEST_SEED"] = seed.joined(separator: "|")
        app.launch()
        XCTAssertTrue(app.staticTexts[seed.last!].waitForExistence(timeout: 8))
        shot("01-danh-sach")

        // Copy text in another app, come back: it is saved automatically.
        XCUIDevice.shared.press(.home)
        sleep(1)
        UIPasteboard.general.string = "Mã giảm giá: SALE50 - hết hạn 31/12"
        app.activate()
        allowPaste()
        XCTAssertTrue(app.staticTexts["Mã giảm giá: SALE50 - hết hạn 31/12"].waitForExistence(timeout: 8))
        shot("02-tu-luu-khi-mo-app")

        // Tap to copy.
        app.staticTexts["Hẹn 7h tối thứ 6 ở quán cà phê nhé"].tap()
        usleep(300_000)
        shot("03-bam-de-copy")
        sleep(2)

        // Swipe right to pin.
        let addr = app.staticTexts["Số tài khoản: 0123456789 - Vietcombank - NGUYEN VAN A"]
        addr.swipeRight()
        shot("04-vuot-phai-de-ghim")
        app.buttons["Ghim"].tap()
        sleep(1)
        shot("05-da-ghim")

        // Swipe left to delete.
        app.staticTexts["Cảm ơn anh, em nhận được hàng rồi ạ!"].swipeLeft()
        shot("06-vuot-trai-de-xoa")
        app.buttons["Xóa"].tap()

        // Long press menu.
        app.staticTexts["Địa chỉ giao hàng: 25 Nguyễn Huệ, Quận 1, TP.HCM"].press(forDuration: 1.2)
        shot("07-menu-giu-lau")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        sleep(1)

        // Accent-free search.
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("dia chi")
        XCTAssertTrue(app.staticTexts["Địa chỉ giao hàng: 25 Nguyễn Huệ, Quận 1, TP.HCM"].waitForExistence(timeout: 3))
        sleep(1)
        shot("08-tim-khong-dau")
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else if app.buttons["Hủy"].exists { app.buttons["Hủy"].tap() }
        sleep(1)

        // Settings with setup guide.
        app.buttons["settingsButton"].tap()
        sleep(1)
        shot("09-cai-dat")
        for title in ["2. Bật bàn phím ClipVault", "3. Gõ 2 lần vào lưng máy để lưu"] {
            let g = app.buttons[title]
            if g.exists { g.tap() }
        }
        sleep(1)
        shot("10-huong-dan")
        app.buttons["Xong"].tap()

        // Keyboard preview.
        app.terminate()
        app.launchArguments = ["-uiTesting", "-reset", "-skipCapture", "-demoKeyboard"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Hẹn 7h tối thứ 6 ở quán cà phê nhé"].waitForExistence(timeout: 8))
        shot("11-ban-phim-clipvault")
        app.staticTexts["Địa chỉ giao hàng: 25 Nguyễn Huệ, Quận 1, TP.HCM"].tap()
        sleep(1)
        shot("12-ban-phim-da-chen")
    }
}
