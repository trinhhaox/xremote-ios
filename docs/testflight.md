# Đưa Xremote lên TestFlight

## Mỗi bản mới

1. Tăng `CURRENT_PROJECT_VERSION` trong `project.yml` (mỗi lần tải lên phải là số chưa dùng), rồi chạy `xcodegen generate`.
2. Chạy test: `cd Packages/RemoteCore && swift test`.
3. Tạo bản lưu trữ:

   ```bash
   xcodebuild archive -project Xremote.xcodeproj -scheme Xremote -configuration Release \
     -destination 'generic/platform=iOS' -archivePath <thư-mục-ra>/Xremote.xcarchive -allowProvisioningUpdates
   ```

4. Mở `Xremote.xcarchive` bằng Xcode, chọn **Distribute App → App Store Connect**. Đừng chọn "TestFlight Internal Only": bản đó không chuyển sang nhóm thử bên ngoài được.
5. Điền "Nội dung cần thử" bên dưới vào TestFlight.

## Lần đầu

- Tạo app trên App Store Connect: iOS, tên Xremote, ngôn ngữ chính tiếng Việt, bundle `vn.xox.xremote.ios`, SKU `xremote-ios`.
- Khai báo mã hoá: app mang theo WebRTC, thư viện tự cài đặt DTLS và SRTP, tức là thuật toán chuẩn dùng thêm ngoài mã hoá của iOS. Nếu phát hành ở Pháp, Apple có thể đòi thêm giấy tờ. Chưa đặt `ITSAppUsesNonExemptEncryption` trong `project.yml` nên mỗi bản sẽ được hỏi lại; đặt khoá này sau khi đã có câu trả lời chính thức.
- Thử nội bộ (thành viên trong tài khoản App Store Connect, tối đa 100 người) không cần Apple duyệt.
- Thử bên ngoài cần Apple duyệt bản đầu tiên, thông tin liên hệ và trang chính sách quyền riêng tư. Người duyệt cũng cần một máy tính đang chạy Xremote để kết nối, hoặc video quay app đang điều khiển máy.
- App không có tài khoản người dùng: mã truy cập chỉ mở phiên trên máy tính của chính người dùng. Ghi rõ điều này cho người duyệt.

## Mô tả bản thử

**Tiếng Việt**

> Xem và điều khiển máy tính của bạn từ iPhone hoặc iPad. Máy tính cần cài Xremote và cùng mạng Tailscale, hoặc cùng mạng nội bộ.

**English**

> View and control your computer from an iPhone or iPad. The computer needs Xremote installed, and must be on the same Tailscale network or the same local network.

## Nội dung cần thử (0.2.0)

**Tiếng Việt**

> - Kết nối qua Tailscale và qua mạng nội bộ
> - Gõ tiếng Việt có dấu vào các app trên máy tính
> - Cử chỉ: di chuột, bấm, kéo, cuộn, phóng to
> - Âm thanh từ máy tính
> - Sao chép và dán chữ giữa hai máy
> - Gửi ảnh, gửi tệp, tải tệp vừa sao chép trên máy tính
> - iPad: xoay màn hình, chuột và bàn phím rời

**English**

> - Connect through Tailscale and over a local network
> - Type accented text into apps on the computer
> - Gestures: move, click, drag, scroll, zoom
> - Sound from the computer
> - Copy and paste text between the two devices
> - Send photos and files, download files copied on the computer
> - iPad: rotation, external mouse and keyboard
