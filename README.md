# ClipVault

App lưu lịch sử clipboard cho iPhone (iOS 17 trở lên).

## Tính năng
- Tự lưu nội dung vừa copy khi mở app (văn bản, link, ảnh)
- Bàn phím ClipVault: mỗi lần bàn phím hiện ra sẽ tự lưu nội dung vừa copy, và bấm vào mục cũ để chèn
- Phím tắt "Lưu clipboard vào ClipVault": gán vào Chạm vào mặt sau (gõ 2 lần lưng máy) để lưu không cần mở app
- Tìm kiếm không dấu ("viet nam" tìm ra "Việt Nam"), ghim, xóa, sửa, chia sẻ
- Bỏ qua mật khẩu copy từ trình quản lý mật khẩu, có nút tạm dừng lưu
- Lưu tối đa 5.000 mục (mục đã ghim không bao giờ bị xóa tự động)

## Cài đặt
1. Tải `ClipVault.ipa` ở mục [Releases](../../releases)
2. Cài bằng công cụ bạn hay dùng (Sideloadly, AltStore, TrollStore, eSign…)
3. Mở app → bánh răng (Cài đặt) → làm theo 3 hướng dẫn

## Giới hạn của iOS
iOS không cho app nào đọc clipboard ngầm khi chỉ bấm Copy. ClipVault lưu khi: mở app, mở bàn phím ClipVault, hoặc chạy phím tắt (gõ lưng máy).

Nếu phím tắt báo "Clipboard đang trống": trong app Phím tắt, thêm tác vụ **Lấy bảng tạm** đứng trước, rồi gán biến Bảng tạm vào ô "Nội dung" của tác vụ ClipVault.
