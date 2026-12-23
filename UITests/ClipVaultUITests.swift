import XCTest
import UIKit

final class ClipVaultUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(seed: [String]? = nil, skipCapture: Bool = true, liveCapture: Bool? = nil) {
        let live = liveCapture ?? !skipCapture
        app.launchArguments = ["-uiTesting", "-reset"] + (skipCapture ? ["-skipCapture"] : []) + (live ? ["-liveCapture"] : [])
        if let seed { app.launchEnvironment["UITEST_SEED"] = seed.joined(separator: "|") }
        app.launch()
    }

    /// iOS asks "Allow Paste?" when the app reads text copied in another app.
    /// While that alert is up the app's main thread is blocked, so only SpringBoard is queried here.
    private func allowPasteIfAsked(timeout: TimeInterval = 10) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        var handled = 0
        var wait = timeout
        // Handle every paste alert that shows up (iOS may ask more than once), then stop.
        while springboard.alerts.firstMatch.waitForExistence(timeout: wait), handled < 4 {
            let alert = springboard.alerts.firstMatch
            let labels = alert.buttons.allElementsBoundByIndex.map(\.label)
            diag("paste alert #\(handled + 1) buttons: " + labels.joined(separator: " | "))
            let allow = alert.buttons.matching(NSPredicate(format: "label ==[c] 'Allow Paste' OR label BEGINSWITH[c] 'Allow' OR label BEGINSWITH[c] 'Cho phép'")).firstMatch
            if allow.exists { allow.tap() } else { alert.buttons.element(boundBy: labels.count - 1).tap() }
            handled += 1
            wait = 3
            sleep(1)
        }
        if handled == 0 { diag("no SpringBoard alert") }
    }

    private func diag(_ text: String) {
        for line in text.split(separator: "\n") { print("DIAG \(line)") }
    }

    private func dumpAppDiag() {
        let d = app.staticTexts["diag"]
        diag("app diag: " + (d.exists ? d.label : "<missing>"))
        diag("runner pasteboard: hasStrings=\(UIPasteboard.general.hasStrings) cc=\(UIPasteboard.general.changeCount)")
    }

    private func cell(_ text: String) -> XCUIElement {
        app.staticTexts[text].firstMatch
    }

    func testEmptyStateOnFirstLaunch() {
        launch()
        XCTAssertTrue(app.otherElements["emptyState"].waitForExistence(timeout: 5)
                      || app.staticTexts["Chưa có gì"].waitForExistence(timeout: 2))
    }

    func testCopiedTextIsSavedAutomaticallyWhenAppOpens() {
        let token = "UITest copy \(Int.random(in: 1000...9999))"
        UIPasteboard.general.string = token
        diag("runner wrote token, cc=\(UIPasteboard.general.changeCount)")
        launch(skipCapture: false)
        allowPasteIfAsked()
        let ok = cell(token).waitForExistence(timeout: 8)
        if !ok { dumpAppDiag(); diag("app tree:\n" + app.debugDescription) }
        XCTAssertTrue(ok, "copied text should appear in history")

        // Copy something new while the app is in background, then come back.
        let token2 = "Lần thứ hai \(Int.random(in: 1000...9999))"
        XCUIDevice.shared.press(.home)
        UIPasteboard.general.string = token2
        app.activate()
        allowPasteIfAsked()
        XCTAssertTrue(cell(token2).waitForExistence(timeout: 8))
        XCTAssertTrue(cell(token).exists, "older item must still be there")
    }

    func testTapCopiesAndShowsToast() {
        launch(seed: ["Một", "Hai"])
        let row = cell("Hai")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["Đã copy"].waitForExistence(timeout: 3))
    }

    func testPinMovesItemToPinnedSection() {
        launch(seed: ["Cũ nhất", "Giữa", "Mới nhất"])
        let row = cell("Cũ nhất")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeRight()
        let pin = app.buttons["Ghim"]
        XCTAssertTrue(pin.waitForExistence(timeout: 3))
        pin.tap()
        XCTAssertTrue(app.staticTexts["pinnedHeader"].waitForExistence(timeout: 3), "pinned section header")
        // Pinned item is shown above the others.
        XCTAssertLessThan(cell("Cũ nhất").frame.minY, cell("Mới nhất").frame.minY)
    }

    func testSwipeToDelete() {
        launch(seed: ["Xóa tôi", "Giữ tôi"])
        let row = cell("Xóa tôi")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        let del = app.buttons["Xóa"]
        XCTAssertTrue(del.waitForExistence(timeout: 3))
        del.tap()
        XCTAssertTrue(waitForDisappear(cell("Xóa tôi")))
        XCTAssertTrue(cell("Giữ tôi").exists)
    }

    func testSearchWithoutAccents() {
        launch(seed: ["Xin chào Việt Nam", "Hello world", "Địa chỉ: 25 Nguyễn Huệ"])
        XCTAssertTrue(cell("Hello world").waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("viet nam")
        XCTAssertTrue(cell("Xin chào Việt Nam").waitForExistence(timeout: 3))
        XCTAssertTrue(waitForDisappear(cell("Hello world")))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10))
        search.typeText("dia chi nguyen hue")
        XCTAssertTrue(cell("Địa chỉ: 25 Nguyễn Huệ").waitForExistence(timeout: 3), "Đ must match d")
    }

    func testPauseStopsSaving() {
        launch(seed: ["Có sẵn"])
        XCTAssertTrue(cell("Có sẵn").waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()
        let toggle = app.switches["pauseToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        let sw = toggle.switches.firstMatch.exists ? toggle.switches.firstMatch : toggle
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        app.buttons["Xong"].tap()
        XCTAssertTrue(app.staticTexts["Đang tạm dừng lưu"].waitForExistence(timeout: 3))

        let token = "Không được lưu \(Int.random(in: 1000...9999))"
        XCUIDevice.shared.press(.home)
        UIPasteboard.general.string = token
        app.activate()
        sleep(3)
        XCTAssertFalse(cell(token).exists, "paused: must not save")
    }

    func testClearAllKeepsPinned() {
        launch(seed: ["Ghim cái này", "Xóa 1", "Xóa 2"])
        let row = cell("Ghim cái này")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeRight()
        app.buttons["Ghim"].tap()
        app.buttons["settingsButton"].tap()
        let clear = app.buttons["clearAllButton"]
        XCTAssertTrue(clear.waitForExistence(timeout: 3))
        clear.tap()
        let confirm = app.buttons["Xóa"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        app.buttons["Xong"].tap()
        XCTAssertTrue(cell("Ghim cái này").waitForExistence(timeout: 3))
        XCTAssertFalse(cell("Xóa 1").exists)
        XCTAssertFalse(cell("Xóa 2").exists)
    }

    func testAutoDeleteAfter7DaysKeepsPinned() {
        app.launchEnvironment["UITEST_SEED_OLD"] = "Cũ 10 ngày"
        app.launchEnvironment["UITEST_SEED_OLD_PINNED"] = "Ghim từ 10 ngày trước"
        launch(seed: ["Mới copy"])
        XCTAssertTrue(cell("Mới copy").waitForExistence(timeout: 5))
        XCTAssertTrue(cell("Ghim từ 10 ngày trước").exists, "pinned item must be kept")
        XCTAssertFalse(cell("Cũ 10 ngày").exists, "unpinned item older than 7 days must be deleted")
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.staticTexts["Tự động xóa"].firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["autoDeletePicker"].firstMatch.exists)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Sau 7 ngày'")).firstMatch.exists
                      || app.staticTexts["Sau 7 ngày"].exists, "default is 7 days")
    }

    func testEditDoesNotCreateDuplicate() {
        let original = "Bản gốc \(Int.random(in: 1000...9999))"
        let edited = "Đã sửa xong"
        UIPasteboard.general.string = original
        // No 1-second polling here: typing non-ASCII text in the simulator goes through the
        // clipboard, which would be captured as separate items. Saving on app open is still tested.
        launch(skipCapture: false, liveCapture: false)
        allowPasteIfAsked()
        XCTAssertTrue(cell(original).waitForExistence(timeout: 8))

        // Long press -> Xem / Sửa -> replace text -> Lưu
        cell(original).press(forDuration: 1.2)
        let editMenu = app.buttons["Xem / Sửa"]
        XCTAssertTrue(editMenu.waitForExistence(timeout: 3))
        editMenu.tap()
        let editor = app.textViews["detailEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        // Put the cursor at the very end, then delete everything.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95)).tap()
        sleep(1)
        editor.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count + 5))
        editor.typeText(edited)
        diag("editor value after typing: \(String(describing: editor.value))")
        app.buttons["saveEditButton"].tap()
        XCTAssertTrue(app.staticTexts["Đã lưu và copy"].waitForExistence(timeout: 5))

        let ok = cell(edited).waitForExistence(timeout: 5)
        if !ok { diag("rows: " + app.cells.allElementsBoundByIndex.map { $0.staticTexts.firstMatch.label }.joined(separator: " || ")) }
        XCTAssertTrue(ok)
        XCTAssertFalse(cell(original).exists)
        diag("rows after edit: " + app.cells.allElementsBoundByIndex.map { $0.staticTexts.firstMatch.label }.joined(separator: " || "))
        XCTAssertEqual(itemRowCount(), 1, "editing must keep exactly one item")

        // Leave and come back: the edited text is on the clipboard now; nothing new is added.
        XCUIDevice.shared.press(.home)
        sleep(1)
        app.activate()
        allowPasteIfAsked(timeout: 3)
        sleep(2)
        XCTAssertEqual(itemRowCount(), 1, "returning to the app must not add a copy")

        // The old text is copied again somewhere else: still one item.
        XCUIDevice.shared.press(.home)
        UIPasteboard.general.string = original
        app.activate()
        allowPasteIfAsked()
        sleep(2)
        diag("rows at end: " + app.cells.allElementsBoundByIndex.map { $0.staticTexts.firstMatch.label }.joined(separator: " || "))
        XCTAssertEqual(itemRowCount(), 1, "copying the original again must not bring back a duplicate")
        XCTAssertTrue(cell(edited).exists)
    }

    /// Number of history items on screen (section headers like "Lịch sử (1)" are also cells; skip them).
    private func itemRowCount() -> Int {
        let headers = ["lịch sử", "gần đây", "đã ghim"]
        return app.cells.allElementsBoundByIndex.filter { c in
            let label = c.staticTexts.firstMatch.label.lowercased()
            return !headers.contains { label.hasPrefix($0) }
        }.count
    }

    private func waitForDisappear(_ el: XCUIElement, timeout: TimeInterval = 4) -> Bool {
        let exp = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: el)
        return XCTWaiter().wait(for: [exp], timeout: timeout) == .completed
    }
}
