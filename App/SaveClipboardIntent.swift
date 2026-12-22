import AppIntents
import Foundation

/// Shortcuts action "Lưu clipboard vào ClipVault". Runs without opening the app,
/// so it can be bound to Back Tap (double tap the back of the iPhone).
struct SaveClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Lưu clipboard vào ClipVault"
    static var description = IntentDescription("Lưu nội dung đang copy vào lịch sử ClipVault. Có thể gán vào Chạm vào mặt sau.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Nội dung", description: "Để trống để lấy nội dung đang copy.")
    var text: String?

    /// Tests replace these to use a temporary folder and a fake pasteboard.
    static var makeStore: () -> ClipStore = { ClipStore(directory: AppGroup.dataDirectory()) }
    static var makePasteboard: () -> PasteboardSource = { SystemPasteboard() }

    static var parameterSummary: some ParameterSummary {
        Summary("Lưu \(\.$text) vào ClipVault")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let store = Self.makeStore()
        store.reloadSettings()
        if store.isPaused {
            return .result(value: "", dialog: "ClipVault đang tạm dừng lưu")
        }
        if let t = text, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.addText(t, source: .shortcut)
            return .result(value: t, dialog: "Đã lưu vào ClipVault")
        }
        let capture = ClipboardCapture(store: store, pasteboard: Self.makePasteboard(),
                                       seenURL: ClipboardCapture.sharedSeenURL(for: store))
        let item = capture.captureNow(source: .shortcut)
        capture.markCurrentAsSeen()
        if let item {
            return .result(value: item.text ?? "Ảnh", dialog: "Đã lưu vào ClipVault")
        }
        return .result(value: "", dialog: "Clipboard đang trống")
    }
}

struct ClipVaultShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveClipboardIntent(),
            phrases: [
                "Lưu clipboard vào \(.applicationName)",
                "Save clipboard to \(.applicationName)",
            ],
            shortTitle: "Lưu clipboard",
            systemImageName: "doc.on.clipboard"
        )
    }
}
