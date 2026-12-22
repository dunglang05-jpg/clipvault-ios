import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var store: ClipStore
    @State private var query = ""
    @State private var showSettings = false
    @State private var detailItem: ClipItem?

    private var results: [ClipItem] { store.search(query) }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("ClipVault")
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Tìm trong lịch sử")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        PasteButton(payloadType: String.self) { strings in
                            DispatchQueue.main.async { model.addFromPasteButton(strings) }
                        }
                        .buttonBorderShape(.capsule)
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("pasteButton")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Cài đặt")
                        .accessibilityIdentifier("settingsButton")
                    }
                }
                .overlay(alignment: .top) {
                    if store.isPaused {
                        Label("Đang tạm dừng lưu", systemImage: "pause.circle.fill")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.orange.opacity(0.9), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(.top, 4)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let toast = model.toast {
                        Text(toast)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.black.opacity(0.8), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(.bottom, 24)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .accessibilityIdentifier("toast")
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if model.isUITesting {
                        Text(model.diag).font(.system(size: 2)).opacity(0.02)
                            .accessibilityIdentifier("diag")
                    }
                }
                .sheet(isPresented: $showSettings) {
                    SettingsView(store: store)
                }
                .sheet(item: $detailItem) { item in
                    ClipDetailView(store: store, itemID: item.id) { id, text in
                        model.saveEdit(id: id, text: text)
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.items.isEmpty {
            EmptyStateView()
        } else if results.isEmpty {
            ContentUnavailableView {
                Label("Không tìm thấy", systemImage: "magnifyingglass")
            } description: {
                Text("Không có mục nào chứa \u{201C}\(query)\u{201D}")
            }
        } else {
            let pinned = results.filter(\.pinned)
            let recent = results.filter { !$0.pinned }
            List {
                if !pinned.isEmpty {
                    Section {
                        ForEach(pinned) { row($0) }
                    } header: {
                        Text("Đã ghim").accessibilityIdentifier("pinnedHeader")
                    }
                }
                if !recent.isEmpty {
                    Section {
                        ForEach(recent) { row($0) }
                    } header: {
                        Text(pinned.isEmpty ? "Lịch sử (\(recent.count))" : "Gần đây (\(recent.count))")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .accessibilityIdentifier("clipList")
        }
    }

    private func row(_ item: ClipItem) -> some View {
        ClipRow(item: item, store: store)
            .contentShape(Rectangle())
            .onTapGesture { model.copy(item) }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    withAnimation { store.delete(id: item.id) }
                } label: {
                    Label("Xóa", systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    withAnimation { store.togglePin(id: item.id) }
                } label: {
                    Label(item.pinned ? "Bỏ ghim" : "Ghim", systemImage: item.pinned ? "pin.slash" : "pin")
                }
                .tint(.orange)
            }
            .contextMenu {
                Button { model.copy(item) } label: { Label("Copy", systemImage: "doc.on.doc") }
                Button { detailItem = item } label: { Label("Xem / Sửa", systemImage: "square.and.pencil") }
                Button { store.togglePin(id: item.id) } label: {
                    Label(item.pinned ? "Bỏ ghim" : "Ghim", systemImage: item.pinned ? "pin.slash" : "pin")
                }
                if let text = item.text {
                    ShareLink(item: text) { Label("Chia sẻ", systemImage: "square.and.arrow.up") }
                } else if let url = store.imageURL(for: item) {
                    ShareLink(item: url) { Label("Chia sẻ", systemImage: "square.and.arrow.up") }
                }
                Button(role: .destructive) { store.delete(id: item.id) } label: { Label("Xóa", systemImage: "trash") }
            }
    }
}

struct ClipRow: View {
    let item: ClipItem
    let store: ClipStore

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            icon
                .frame(width: 28, height: 28)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                if item.kind == .image, let url = store.imageURL(for: item), let img = Thumbnail.load(url, maxPixel: 300) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel("Ảnh")
                } else {
                    Text(item.preview)
                        .font(.body)
                        .lineLimit(4)
                        .foregroundStyle(item.kind == .link ? Color.accentColor : Color.primary)
                }
                HStack(spacing: 6) {
                    Text(TimeText.relative(item.lastCopiedAt))
                    if item.copyCount > 1 { Text("· \(item.copyCount) lần") }
                    if item.source == .keyboard { Text("· bàn phím") }
                    if item.source == .shortcut { Text("· phím tắt") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if item.pinned {
                Image(systemName: "pin.fill").foregroundStyle(.orange).font(.caption)
                    .accessibilityLabel("Đã ghim")
            }
        }
        .padding(.vertical, 2)
        .accessibilityIdentifier("clipRow")
    }

    @ViewBuilder
    private var icon: some View {
        switch item.kind {
        case .text: Image(systemName: "text.alignleft").foregroundStyle(.blue)
        case .link: Image(systemName: "link").foregroundStyle(.green)
        case .image: Image(systemName: "photo").foregroundStyle(.purple)
        }
    }
}

struct EmptyStateView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Chưa có gì", systemImage: "doc.on.clipboard")
        } description: {
            Text("Copy một đoạn văn bản rồi mở ClipVault, hoặc dùng bàn phím ClipVault / gõ 2 lần vào lưng máy. Xem hướng dẫn trong Cài đặt (biểu tượng bánh răng).")
        }
        .accessibilityIdentifier("emptyState")
    }
}

struct ClipDetailView: View {
    @ObservedObject var store: ClipStore
    let itemID: UUID
    var onSave: (UUID, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            Group {
                if let item = store.item(id: itemID) {
                    if item.kind == .image, let url = store.imageURL(for: item), let img = UIImage(contentsOfFile: url.path) {
                        ScrollView { Image(uiImage: img).resizable().scaledToFit().padding() }
                    } else {
                        TextEditor(text: $draft)
                            .padding(.horizontal)
                            .accessibilityIdentifier("detailEditor")
                            .onAppear { draft = item.text ?? "" }
                    }
                } else {
                    Text("Mục này đã bị xóa")
                }
            }
            .navigationTitle("Chi tiết")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(itemID, draft)
                        dismiss()
                    }
                    .accessibilityIdentifier("saveEditButton")
                    .disabled(store.item(id: itemID)?.kind == .image)
                }
            }
        }
    }
}
