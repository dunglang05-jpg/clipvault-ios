import UIKit
import SwiftUI

final class KeyboardModel: ObservableObject {
    @Published var hasFullAccess: Bool = false
    @Published var showGlobe: Bool = true
    @Published var notice: String?
    let store: ClipStore

    init(store: ClipStore) { self.store = store }
}

struct KeyboardActions {
    var insert: (String) -> Void
    var copyItem: (ClipItem) -> Void
    var deleteBackward: () -> Void
    var newline: () -> Void
    var space: () -> Void
}

final class KeyboardViewController: UIInputViewController {
    private var store: ClipStore!
    private var capture: ClipboardCapture!
    private var model: KeyboardModel!
    private var host: UIHostingController<KeyboardView>!
    private let globeButton = UIButton(type: .system)
    private var timer: Timer?
    private var heightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        store = ClipStore(directory: AppGroup.dataDirectory())
        capture = ClipboardCapture(store: store, pasteboard: SystemPasteboard(), key: "cv.keyboard.lastChangeCount",
                                   seenURL: ClipboardCapture.sharedSeenURL(for: store))
        model = KeyboardModel(store: store)

        let actions = KeyboardActions(
            insert: { [weak self] text in self?.textDocumentProxy.insertText(text) },
            copyItem: { [weak self] item in self?.copyToClipboard(item) },
            deleteBackward: { [weak self] in self?.textDocumentProxy.deleteBackward() },
            newline: { [weak self] in self?.textDocumentProxy.insertText("\n") },
            space: { [weak self] in self?.textDocumentProxy.insertText(" ") }
        )
        host = UIHostingController(rootView: KeyboardView(model: model, store: store, actions: actions))
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)

        // The globe key must be a UIKit control so iOS can show the keyboard-switcher menu.
        globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        globeButton.tintColor = .label
        globeButton.backgroundColor = UIColor.secondarySystemBackground
        globeButton.layer.cornerRadius = 8
        globeButton.translatesAutoresizingMaskIntoConstraints = false
        globeButton.accessibilityLabel = "Bàn phím tiếp theo"
        globeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        view.addSubview(globeButton)
        NSLayoutConstraint.activate([
            globeButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            globeButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            globeButton.widthAnchor.constraint(equalToConstant: 44),
            globeButton.heightAnchor.constraint(equalToConstant: 42),
        ])

        let h = view.heightAnchor.constraint(equalToConstant: 290)
        h.priority = UILayoutPriority(999)
        h.isActive = true
        heightConstraint = h
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, self.hasFullAccess else { return }
            self.capture.captureIfChanged(source: .keyboard)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate()
        timer = nil
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let needsGlobe = needsInputModeSwitchKey
        globeButton.isHidden = !needsGlobe
        if model.showGlobe != needsGlobe { model.showGlobe = needsGlobe }
    }

    private func refresh() {
        model.hasFullAccess = hasFullAccess
        store.reload()
        if hasFullAccess {
            // Saves whatever was copied since last time: open this keyboard and the copy is in history.
            capture.captureIfChanged(source: .keyboard)
            model.notice = AppGroup.isShared ? nil : "Không mở được dữ liệu chung với app. Hãy cài lại app."
        } else {
            model.notice = "Bật \"Cho phép truy cập đầy đủ\" cho bàn phím ClipVault trong Cài đặt để lưu và xem lịch sử."
        }
    }

    private func copyToClipboard(_ item: ClipItem) {
        guard hasFullAccess else { return }
        ClipboardWriter.copy(item, store: store)
        capture.markCurrentAsSeen()
        store.touch(id: item.id)
    }
}

struct KeyboardView: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var store: ClipStore
    let actions: KeyboardActions
    @State private var tab = 0
    @State private var flash: String?

    private var list: [ClipItem] {
        let all = tab == 0 ? store.items : store.items.filter(\.pinned)
        return Array(all.prefix(300))
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Picker("", selection: $tab) {
                    Text("Gần đây").tag(0)
                    Text("Đã ghim").tag(1)
                }
                .pickerStyle(.segmented)
                if let flash {
                    Text(flash).font(.caption.weight(.semibold)).foregroundStyle(.green)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)

            if let notice = model.notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(8)
            }

            if list.isEmpty && model.notice == nil {
                Spacer()
                Text(tab == 0 ? "Chưa có mục nào. Copy một đoạn văn bản, nó sẽ hiện ở đây." : "Chưa ghim mục nào.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(list) { item in
                            KeyboardClipCell(item: item, store: store)
                                .onTapGesture { tap(item) }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }

            HStack(spacing: 6) {
                if model.showGlobe { Color.clear.frame(width: 44, height: 42) }
                KeyButton(systemImage: nil, title: "dấu cách", action: actions.space)
                KeyButton(systemImage: "delete.left", title: nil, action: actions.deleteBackward)
                    .frame(width: 56)
                KeyButton(systemImage: "return", title: nil, action: actions.newline)
                    .frame(width: 56)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        }
    }

    private func tap(_ item: ClipItem) {
        switch item.kind {
        case .text, .link:
            actions.insert(item.text ?? "")
            show("Đã chèn")
        case .image:
            actions.copyItem(item)
            show("Đã copy ảnh, giữ ô nhập để Dán")
        }
    }

    private func show(_ text: String) {
        flash = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if flash == text { flash = nil } }
    }
}

private struct KeyboardClipCell: View {
    let item: ClipItem
    let store: ClipStore

    var body: some View {
        HStack(spacing: 8) {
            if item.pinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.orange) }
            if item.kind == .image, let url = store.imageURL(for: item), let img = Thumbnail.load(url, maxPixel: 120) {
                Image(uiImage: img).resizable().scaledToFit().frame(height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Text("Ảnh").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text(item.preview)
                    .font(.subheadline)
                    .lineLimit(2)
                    .foregroundStyle(Color.primary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }
}

private struct KeyButton: View {
    let systemImage: String?
    let title: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage { Image(systemName: systemImage) } else { Text(title ?? "") }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Color(UIColor.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
    }
}
