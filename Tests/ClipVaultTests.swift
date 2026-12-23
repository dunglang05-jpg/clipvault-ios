import XCTest
import UIKit
@testable import ClipVault

final class FakePasteboard: PasteboardSource {
    var changeCount = 0
    var types: [String] = []
    var stringValue: String?
    var urlValue: URL?
    var image: Data?
    var stringReads = 0

    var hasStrings: Bool { stringValue != nil }
    var hasURLs: Bool { urlValue != nil }
    var hasImages: Bool { image != nil }
    var string: String? { stringReads += 1; return stringValue }
    var url: URL? { urlValue }
    func imageData() -> Data? { image }

    func copy(_ s: String, types: [String] = ["public.utf8-plain-text"]) {
        stringValue = s; urlValue = nil; image = nil; self.types = types; changeCount += 1
    }
    func copyURL(_ u: URL) {
        urlValue = u; stringValue = u.absoluteString; image = nil; types = ["public.url"]; changeCount += 1
    }
    func copyImage(_ d: Data) {
        image = d; stringValue = nil; urlValue = nil; types = ["public.png"]; changeCount += 1
    }
}

final class ClipStoreTests: XCTestCase {
    var dir: URL!

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cvtest-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    /// Auto-delete is turned off here because these tests use fixed dates from 1970.
    func makeStore(max: Int = 5000) -> ClipStore {
        let s = ClipStore(directory: dir, maxItems: max)
        if s.autoDeleteDays != 0 { s.setAutoDeleteDays(0) }
        return s
    }

    func testAddTextPersistsAcrossInstances() {
        let a = makeStore()
        XCTAssertNotNil(a.addText("Xin chào thế giới", source: .app))
        let b = makeStore()
        XCTAssertEqual(b.items.count, 1)
        XCTAssertEqual(b.items.first?.text, "Xin chào thế giới")
        XCTAssertEqual(b.items.first?.kind, .text)
    }

    func testEmptyAndWhitespaceIgnored() {
        let s = makeStore()
        XCTAssertNil(s.addText("", source: .app))
        XCTAssertNil(s.addText("   \n\t ", source: .app))
        XCTAssertTrue(s.items.isEmpty)
    }

    func testNewestFirstAndDuplicateMovesToTop() {
        let s = makeStore()
        let t0 = Date(timeIntervalSince1970: 1000)
        s.addText("một", source: .app, date: t0)
        s.addText("hai", source: .app, date: t0.addingTimeInterval(1))
        s.addText("ba", source: .app, date: t0.addingTimeInterval(2))
        XCTAssertEqual(s.items.map(\.text), ["ba", "hai", "một"])
        s.addText("một", source: .app, date: t0.addingTimeInterval(3))
        XCTAssertEqual(s.items.map(\.text), ["một", "ba", "hai"])
        XCTAssertEqual(s.items.count, 3)
        XCTAssertEqual(s.items.first?.copyCount, 2)
    }

    func testLinkDetection() {
        XCTAssertTrue(ClipStore.isLink("https://apple.com/vn"))
        XCTAssertTrue(ClipStore.isLink("www.google.com"))
        XCTAssertFalse(ClipStore.isLink("xem https://apple.com nhé"))
        XCTAssertFalse(ClipStore.isLink("chỉ là chữ"))
        let s = makeStore()
        XCTAssertEqual(s.addText("https://apple.com", source: .app)?.kind, .link)
    }

    func testPinSortsFirstAndPersists() {
        let s = makeStore()
        let t0 = Date(timeIntervalSince1970: 1000)
        let old = s.addText("cũ", source: .app, date: t0)!
        s.addText("mới", source: .app, date: t0.addingTimeInterval(10))
        s.togglePin(id: old.id)
        XCTAssertEqual(s.items.first?.text, "cũ")
        XCTAssertTrue(s.items.first!.pinned)
        XCTAssertEqual(makeStore().items.first?.text, "cũ")
        s.togglePin(id: old.id)
        XCTAssertEqual(s.items.first?.text, "mới")
    }

    func testDeleteAndDeleteAllKeepsPinned() {
        let s = makeStore()
        let a = s.addText("a", source: .app)!
        let b = s.addText("b", source: .app)!
        s.addText("c", source: .app)
        s.delete(id: a.id)
        XCTAssertEqual(Set(s.items.compactMap(\.text)), ["b", "c"])
        s.setPinned(id: b.id, true)
        s.deleteAll(keepPinned: true)
        XCTAssertEqual(s.items.map(\.text), ["b"])
        XCTAssertEqual(makeStore().items.map(\.text), ["b"])
    }

    func testSearchIsAccentAndCaseInsensitive() {
        let s = makeStore()
        s.addText("Xin chào Việt Nam", source: .app)
        s.addText("Hello world", source: .app)
        s.addText("Địa chỉ nhà: 12 Lê Lợi", source: .app)
        XCTAssertEqual(s.search("chao").map(\.text), ["Xin chào Việt Nam"])
        XCTAssertEqual(s.search("VIET nam").map(\.text), ["Xin chào Việt Nam"])
        XCTAssertEqual(s.search("le loi").map(\.text), ["Địa chỉ nhà: 12 Lê Lợi"])
        XCTAssertEqual(s.search("dia chi").map(\.text), ["Địa chỉ nhà: 12 Lê Lợi"])
        XCTAssertEqual(s.search("ĐỊA").map(\.text), ["Địa chỉ nhà: 12 Lê Lợi"])
        XCTAssertEqual(s.search("so dien thoai").count, 0)
        XCTAssertEqual(s.search("").count, 3)
        XCTAssertTrue(s.search("không có").isEmpty)
    }

    func testLimitRemovesOldestButKeepsPinned() {
        let s = makeStore(max: 3)
        let t0 = Date(timeIntervalSince1970: 1000)
        let first = s.addText("1", source: .app, date: t0)!
        s.setPinned(id: first.id, true)
        for i in 2...6 { s.addText("\(i)", source: .app, date: t0.addingTimeInterval(Double(i))) }
        XCTAssertEqual(s.items.count, 3)
        XCTAssertEqual(s.items.map(\.text), ["1", "6", "5"])
    }

    func testTwoInstancesMergeWrites() {
        // Simulates the app and the keyboard writing at different times.
        let app = makeStore()
        let keyboard = makeStore()
        app.addText("từ app", source: .app)
        keyboard.addText("từ bàn phím", source: .keyboard)
        app.reload()
        XCTAssertEqual(Set(app.items.compactMap(\.text)), ["từ app", "từ bàn phím"])
    }

    func testEditedItemIsNotDuplicatedWhenOriginalIsCopiedAgain() {
        let s = makeStore()
        let item = s.addText("bản gốc", source: .app)!
        s.updateText(id: item.id, to: "bản đã sửa")
        // The original text is still on the clipboard and gets captured again (app, keyboard or shortcut).
        let again = s.addText("bản gốc", source: .keyboard)
        XCTAssertEqual(s.items.count, 1)
        XCTAssertEqual(again?.id, item.id)
        XCTAssertEqual(s.items.first?.text, "bản đã sửa")
        // Also true after restarting (aliases are saved).
        let reopened = makeStore()
        reopened.addText("bản gốc", source: .app)
        XCTAssertEqual(reopened.items.map(\.text), ["bản đã sửa"])
    }

    func testEditingTwiceRemembersAllOldTexts() {
        let s = makeStore()
        let item = s.addText("v1", source: .app)!
        s.updateText(id: item.id, to: "v2")
        s.updateText(id: item.id, to: "v3")
        s.addText("v1", source: .app)
        s.addText("v2", source: .app)
        XCTAssertEqual(s.items.map(\.text), ["v3"])
    }

    func testEditBackToOriginalWorks() {
        let s = makeStore()
        let item = s.addText("A", source: .app)!
        s.updateText(id: item.id, to: "B")
        s.updateText(id: item.id, to: "A")
        XCTAssertEqual(s.items.map(\.text), ["A"])
        s.addText("B", source: .app)
        XCTAssertEqual(s.items.count, 1, "B is now an old version of the same item")
    }

    func testEditToTextOfAnotherItemMergesThem() {
        let s = makeStore()
        let a = s.addText("trùng", source: .app)!
        let b = s.addText("sẽ sửa", source: .app)!
        s.setPinned(id: a.id, true)
        s.updateText(id: b.id, to: "trùng")
        XCTAssertEqual(s.items.count, 1)
        XCTAssertEqual(s.items.first?.text, "trùng")
        XCTAssertTrue(s.items.first!.pinned, "merged item keeps the pin")
    }

    func testOldHistoryWithoutAliasesStillLoads() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = #"[{"id":"7E57D004-2B97-0E7A-B45F-5387367791CD","kind":"text","text":"cũ","createdAt":700000000,"lastCopiedAt":700000000,"pinned":false,"copyCount":1,"source":"app"}]"#
        try Data(json.utf8).write(to: dir.appendingPathComponent("items.json"))
        // The sample is from 2023, so turn auto-delete off first; this test is only about loading.
        try Data(#"{"autoDeleteDays":0}"#.utf8).write(to: dir.appendingPathComponent("settings.json"))
        XCTAssertEqual(makeStore().items.map(\.text), ["cũ"])
    }

    func testUpdateText() {
        let s = makeStore()
        let item = s.addText("sai chính tả", source: .app)!
        s.updateText(id: item.id, to: "đúng chính tả")
        XCTAssertEqual(makeStore().items.first?.text, "đúng chính tả")
    }

    func testImageSavedDedupedAndFileRemovedOnDelete() throws {
        let s = makeStore()
        let png = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        let item = try XCTUnwrap(s.addImage(png, source: .app))
        XCTAssertEqual(item.kind, .image)
        let url = try XCTUnwrap(s.imageURL(for: item))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNotNil(Thumbnail.load(url, maxPixel: 10))
        s.addImage(png, source: .app)
        XCTAssertEqual(s.items.count, 1)
        s.delete(id: item.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testPausedSettingSharedBetweenInstances() {
        let a = makeStore()
        a.setPaused(true)
        let b = makeStore()
        XCTAssertTrue(b.isPaused)
        a.setPaused(false)
        b.reloadSettings()
        XCTAssertFalse(b.isPaused)
    }

    func testCorruptFileDoesNotCrash() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent("items.json"))
        let s = makeStore()
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertNotNil(s.addText("ok", source: .app))
    }
}

final class AutoDeleteTests: XCTestCase {
    var dir: URL!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let day: TimeInterval = 86_400

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cvauto-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    func store(at date: Date) -> ClipStore {
        let s = ClipStore(directory: dir)
        s.now = { date }
        return s
    }

    func testDefaultIsSevenDays() {
        XCTAssertEqual(ClipStore(directory: dir).autoDeleteDays, 7)
    }

    func testOldUnpinnedDeletedPinnedKept() {
        let s = store(at: t0)
        s.addText("cũ", source: .app, date: t0)
        let pinned = s.addText("ghim", source: .app, date: t0)!
        s.setPinned(id: pinned.id, true)
        s.addText("6 ngày", source: .app, date: t0.addingTimeInterval(6 * day))

        let later = store(at: t0.addingTimeInterval(8 * day))
        later.purgeExpired()
        XCTAssertEqual(Set(later.items.compactMap(\.text)), ["ghim", "6 ngày"])
        // Also persisted for the keyboard / next launch.
        XCTAssertEqual(Set(store(at: t0.addingTimeInterval(8 * day)).items.compactMap(\.text)), ["ghim", "6 ngày"])
    }

    func testOpeningStoreLaterPurgesAutomatically() {
        let s = store(at: t0)
        s.addText("sẽ hết hạn", source: .app, date: t0)
        let s2 = ClipStore(directory: dir)
        s2.now = { self.t0.addingTimeInterval(7 * self.day + 1) }
        s2.reload()
        XCTAssertTrue(s2.items.isEmpty)
    }

    func testCopyingAgainResetsTheClock() {
        let s = store(at: t0)
        s.addText("dùng lại", source: .app, date: t0)
        s.now = { self.t0.addingTimeInterval(6 * self.day) }
        s.addText("dùng lại", source: .app, date: t0.addingTimeInterval(6 * day))
        s.now = { self.t0.addingTimeInterval(10 * self.day) }
        s.purgeExpired()
        XCTAssertEqual(s.items.map(\.text), ["dùng lại"])
    }

    func testOffKeepsEverything() {
        let s = store(at: t0)
        s.setAutoDeleteDays(0)
        s.addText("giữ", source: .app, date: t0)
        s.now = { self.t0.addingTimeInterval(400 * self.day) }
        s.purgeExpired()
        XCTAssertEqual(s.items.count, 1)
    }

    func testChangingSettingPurgesImmediatelyAndIsShared() {
        let s = store(at: t0.addingTimeInterval(3 * day))
        s.setAutoDeleteDays(0)
        s.addText("3 ngày trước", source: .app, date: t0)
        s.setAutoDeleteDays(1)
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertEqual(ClipStore(directory: dir).autoDeleteDays, 1)
    }

    func testOldSettingsFileStillLoads() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(#"{"paused":true}"#.utf8).write(to: dir.appendingPathComponent("settings.json"))
        let s = ClipStore(directory: dir)
        XCTAssertTrue(s.isPaused)
        XCTAssertEqual(s.autoDeleteDays, 7)
    }

    func testExpiredImageFileRemoved() throws {
        let s = store(at: t0)
        let png = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { ctx in
            UIColor.green.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let item = try XCTUnwrap(s.addImage(png, source: .app, date: t0))
        let url = try XCTUnwrap(s.imageURL(for: item))
        s.now = { self.t0.addingTimeInterval(8 * self.day) }
        s.purgeExpired()
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}

final class CaptureTests: XCTestCase {
    var dir: URL!
    var defaults: UserDefaults!
    var store: ClipStore!
    var pb: FakePasteboard!
    var capture: ClipboardCapture!

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cvcap-\(UUID().uuidString)")
        let suite = "cvcap-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        store = ClipStore(directory: dir)
        pb = FakePasteboard()
        capture = ClipboardCapture(store: store, pasteboard: pb, defaults: defaults)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    func testCapturesEachNewCopyOnce() {
        pb.copy("đoạn 1")
        XCTAssertNotNil(capture.captureIfChanged(source: .app))
        let reads = pb.stringReads
        XCTAssertNil(capture.captureIfChanged(source: .app), "same changeCount must not read again")
        XCTAssertEqual(pb.stringReads, reads, "no extra clipboard read (avoids paste prompts)")
        pb.copy("đoạn 2")
        capture.captureIfChanged(source: .app)
        XCTAssertEqual(store.items.map(\.text), ["đoạn 2", "đoạn 1"])
    }

    func testLastSeenSurvivesRestart() {
        pb.copy("x")
        capture.captureIfChanged(source: .app)
        let again = ClipboardCapture(store: store, pasteboard: pb, defaults: defaults)
        XCTAssertNil(again.captureIfChanged(source: .app))
    }

    func testPausedDoesNotSave() {
        store.setPaused(true)
        pb.copy("bí mật")
        XCTAssertNil(capture.captureIfChanged(source: .app))
        XCTAssertTrue(store.items.isEmpty)
        store.setPaused(false)
        pb.copy("bình thường")
        XCTAssertNotNil(capture.captureIfChanged(source: .app))
    }

    func testPasswordManagerContentSkipped() {
        pb.copy("P@ssw0rd!", types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])
        XCTAssertNil(capture.captureIfChanged(source: .app))
        XCTAssertTrue(store.items.isEmpty)
    }

    func testURLSavedAsLink() {
        pb.copyURL(URL(string: "https://www.apple.com/vn/iphone/")!)
        let item = capture.captureIfChanged(source: .app)
        XCTAssertEqual(item?.kind, .link)
        XCTAssertEqual(item?.text, "https://www.apple.com/vn/iphone/")
    }

    func testImageCaptured() {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { ctx in
            UIColor.blue.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        pb.copyImage(png)
        XCTAssertEqual(capture.captureIfChanged(source: .app)?.kind, .image)
    }

    func testAppAndKeyboardShareWhatTheyHaveSeen() {
        let seen = ClipboardCapture.sharedSeenURL(for: store)
        let appCapture = ClipboardCapture(store: store, pasteboard: pb, key: "a", seenURL: seen)
        let keyboardCapture = ClipboardCapture(store: store, pasteboard: pb, key: "k", seenURL: seen)
        let item = store.addText("gốc", source: .app)!
        pb.copy("gốc")
        XCTAssertNotNil(appCapture.captureIfChanged(source: .app))
        store.updateText(id: item.id, to: "đã sửa")
        XCTAssertNil(keyboardCapture.captureIfChanged(source: .keyboard), "keyboard must not save the same copy again")
        XCTAssertEqual(store.items.map(\.text), ["đã sửa"])
    }

    func testMarkSeenSkipsOwnCopy() {
        pb.copy("tự copy")
        capture.markCurrentAsSeen()
        XCTAssertNil(capture.captureIfChanged(source: .app))
    }
}

final class IntentTests: XCTestCase {
    var dir: URL!
    var pb: FakePasteboard!

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cvint-\(UUID().uuidString)")
        pb = FakePasteboard()
        let d = dir!
        let p = pb!
        SaveClipboardIntent.makeStore = { ClipStore(directory: d) }
        SaveClipboardIntent.makePasteboard = { p }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    @MainActor
    func testIntentSavesGivenText() async throws {
        var intent = SaveClipboardIntent()
        intent.text = "từ phím tắt"
        _ = try await intent.perform()
        let s = ClipStore(directory: dir)
        XCTAssertEqual(s.items.first?.text, "từ phím tắt")
        XCTAssertEqual(s.items.first?.source, .shortcut)
    }

    @MainActor
    func testIntentReadsClipboardWhenNoText() async throws {
        pb.copy("đang copy")
        var intent = SaveClipboardIntent()
        intent.text = nil
        _ = try await intent.perform()
        XCTAssertEqual(ClipStore(directory: dir).items.first?.text, "đang copy")
    }

    @MainActor
    func testIntentRespectsPause() async throws {
        ClipStore(directory: dir).setPaused(true)
        var intent = SaveClipboardIntent()
        intent.text = "không được lưu"
        _ = try await intent.perform()
        XCTAssertTrue(ClipStore(directory: dir).items.isEmpty)
    }

    func testAppGroupFallbackIsWritable() throws {
        let url = AppGroup.dataDirectory()
        let probe = url.appendingPathComponent("t.txt")
        try Data("x".utf8).write(to: probe)
        try FileManager.default.removeItem(at: probe)
    }
}
