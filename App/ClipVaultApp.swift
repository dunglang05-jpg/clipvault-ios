import SwiftUI
import UIKit

@main
struct ClipVaultApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if ProcessInfo.processInfo.arguments.contains("-demoKeyboard") {
                    KeyboardPreviewView(store: model.store)
                } else {
                    ContentView(store: model.store)
                }
            }
            .environmentObject(model)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: model.becameActive()
            default: model.resignedActive()
            }
        }
    }
}

final class AppModel: ObservableObject {
    let store: ClipStore
    let capture: ClipboardCapture
    let isUITesting: Bool

    @Published var toast: String?
    @Published var diag: String = ""
    private var toastWork: DispatchWorkItem?
    private var timer: Timer?

    init() {
        let args = ProcessInfo.processInfo.arguments
        isUITesting = args.contains("-uiTesting")
        let dir: URL
        let defaults: UserDefaults
        if isUITesting {
            dir = FileManager.default.temporaryDirectory.appendingPathComponent("ClipVaultUITest", isDirectory: true)
            defaults = UserDefaults(suiteName: "ClipVaultUITest") ?? .standard
            if args.contains("-reset") {
                try? FileManager.default.removeItem(at: dir)
                defaults.removePersistentDomain(forName: "ClipVaultUITest")
            }
        } else {
            dir = AppGroup.dataDirectory()
            defaults = .standard
        }
        store = ClipStore(directory: dir)
        capture = ClipboardCapture(store: store, pasteboard: SystemPasteboard(), defaults: defaults,
                                   seenURL: ClipboardCapture.sharedSeenURL(for: store))

        if let seed = ProcessInfo.processInfo.environment["UITEST_SEED"], !seed.isEmpty {
            let base = Date().addingTimeInterval(-3600)
            for (i, s) in seed.components(separatedBy: "|").enumerated() {
                store.addText(s, source: .manual, date: base.addingTimeInterval(Double(i)))
            }
        }
        let env = ProcessInfo.processInfo.environment
        if env["UITEST_SEED_OLD"] != nil || env["UITEST_SEED_OLD_PINNED"] != nil {
            let old = Date().addingTimeInterval(-10 * 86_400)
            var list = store.items
            for s in (env["UITEST_SEED_OLD"] ?? "").components(separatedBy: "|") where !s.isEmpty {
                list.append(ClipItem(kind: .text, text: s, date: old, source: .manual))
            }
            for s in (env["UITEST_SEED_OLD_PINNED"] ?? "").components(separatedBy: "|") where !s.isEmpty {
                list.append(ClipItem(kind: .text, text: s, date: old, pinned: true, source: .manual))
            }
            store.replaceAllForTesting(list)
        }
        if args.contains("-skipCapture") {
            capture.markCurrentAsSeen()
        }
    }

    func becameActive() {
        store.reload()
        let pb = UIPasteboard.general
        let before = capture.lastSeenChangeCount
        let item = capture.captureIfChanged(source: .app)
        if isUITesting {
            diag = "cc=\(pb.changeCount) seen=\(before) hasStrings=\(pb.hasStrings) types=\(pb.types) saved=\(item?.text ?? "nil") count=\(store.items.count)"
        }
        // The clipboard can change a moment after the app comes back; check again shortly.
        for delay in [0.4, 1.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.capture.captureIfChanged(source: .app)
            }
        }
        timer?.invalidate()
        // In UI tests the simulator may sync the Mac's clipboard at random times; only poll when asked.
        if isUITesting && !ProcessInfo.processInfo.arguments.contains("-liveCapture") { return }
        // While the app is open, notice new copies (e.g. copied from the share sheet or split view).
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.capture.captureIfChanged(source: .app)
        }
    }

    func resignedActive() {
        timer?.invalidate()
        timer = nil
    }

    func copy(_ item: ClipItem) {
        ClipboardWriter.copy(item, store: store)
        capture.markCurrentAsSeen()
        store.touch(id: item.id)
        showToast(item.kind == .image ? "Đã copy ảnh" : "Đã copy")
    }

    /// Saves an edit and puts the edited text on the clipboard, without creating a second item.
    func saveEdit(id: UUID, text: String) {
        guard let item = store.updateText(id: id, to: text, date: Date()) else { return }
        ClipboardWriter.copy(item, store: store)
        capture.markCurrentAsSeen()
        showToast("Đã lưu và copy")
    }

    func addFromPasteButton(_ strings: [String]) {
        var added = 0
        for s in strings where store.addText(s, source: .manual) != nil { added += 1 }
        showToast(added > 0 ? "Đã lưu" : "Clipboard trống")
    }

    func showToast(_ text: String) {
        toastWork?.cancel()
        withAnimation { toast = text }
        let work = DispatchWorkItem { [weak self] in withAnimation { self?.toast = nil } }
        toastWork = work
        // Slow CI simulators need longer to see the toast.
        DispatchQueue.main.asyncAfter(deadline: .now() + (isUITesting ? 6 : 1.6), execute: work)
    }
}
