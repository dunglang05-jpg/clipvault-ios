import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: ClipStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Tạm dừng lưu", isOn: Binding(
                        get: { store.isPaused },
                        set: { store.setPaused($0) }
                    ))
                    .accessibilityIdentifier("pauseToggle")
                    LabeledContent("Số mục đã lưu", value: "\(store.items.count)")
                    LabeledContent("Đã ghim", value: "\(store.items.filter(\.pinned).count)")
                } header: {
                    Text("Lưu clipboard")
                } footer: {
                    Text("Mật khẩu copy từ trình quản lý mật khẩu (1Password, Bitwarden…) sẽ không được lưu.")
                }

                Section {
                    Picker("Tự động xóa", selection: Binding(
                        get: { store.autoDeleteDays },
                        set: { store.setAutoDeleteDays($0) }
                    )) {
                        Text("Không bao giờ").tag(0)
                        Text("Sau 1 ngày").tag(1)
                        Text("Sau 7 ngày").tag(7)
                        Text("Sau 30 ngày").tag(30)
                    }
                    .accessibilityIdentifier("autoDeletePicker")
                } header: {
                    Text("Tự động xóa")
                } footer: {
                    Text("Mục không được copy lại trong khoảng thời gian này sẽ tự xóa. Mục đã ghim luôn được giữ lại.")
                }

                Section("Hướng dẫn cài đặt") {
                    GuideRow(title: "1. Không bị hỏi \"Cho phép dán\"", steps: [
                        "Mở Cài đặt → ClipVault",
                        "Dán từ ứng dụng khác → chọn Cho phép",
                    ])
                    GuideRow(title: "2. Bật bàn phím ClipVault", steps: [
                        "Cài đặt → Cài đặt chung → Bàn phím → Bàn phím",
                        "Thêm bàn phím mới… → chọn ClipVault",
                        "Bấm vào ClipVault → bật Cho phép truy cập đầy đủ",
                        "Khi gõ, bấm giữ nút quả địa cầu để chọn ClipVault. Mỗi lần mở bàn phím, nội dung vừa copy sẽ tự được lưu.",
                    ])
                    GuideRow(title: "3. Gõ 2 lần vào lưng máy để lưu", steps: [
                        "Mở app Phím tắt → bấm + → Thêm tác vụ",
                        "Tìm \"ClipVault\" → chọn \"Lưu clipboard vào ClipVault\" → bấm Xong",
                        "Cài đặt → Trợ năng → Cảm ứng → Chạm vào mặt sau",
                        "Chạm hai lần → chọn phím tắt vừa tạo",
                        "Từ giờ copy xong, gõ 2 lần vào lưng máy là được lưu.",
                    ])
                    Button("Mở Cài đặt của ClipVault") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }

                Section {
                    Button("Xóa tất cả (giữ mục đã ghim)", role: .destructive) { confirmClear = true }
                        .accessibilityIdentifier("clearAllButton")
                } header: {
                    Text("Dữ liệu")
                } footer: {
                    Text(AppGroup.isShared
                         ? "Dữ liệu dùng chung với bàn phím: OK."
                         : "Chú ý: không mở được vùng dữ liệu chung, bàn phím ClipVault sẽ không thấy lịch sử. Hãy cài lại app bằng công cụ có hỗ trợ App Group.")
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
            .confirmationDialog("Xóa toàn bộ lịch sử chưa ghim?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Xóa", role: .destructive) { store.deleteAll(keepPinned: true) }
                Button("Hủy", role: .cancel) {}
            }
        }
    }
}

private struct GuideRow: View {
    let title: String
    let steps: [String]

    var body: some View {
        DisclosureGroup(title) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(steps, id: \.self) { step in
                    Text("• " + step).font(.subheadline)
                }
            }
            .padding(.vertical, 4)
        }
    }
}
