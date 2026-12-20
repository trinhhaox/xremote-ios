# Xremote cho iPhone và iPad

App để xem và điều khiển máy tính đang chạy Xremote, qua Tailscale hoặc mạng nội bộ.

App được viết theo [đặc tả giao thức](docs/xremote-client-protocol-v1.md). Không chép hay chuyển ngữ mã của Xremote trên máy tính (AGPL) vào repo này; khi giao thức thiếu thông tin, bổ sung đặc tả trước.

## Làm được gì

- Xem màn hình và nghe tiếng máy tính; điều khiển bằng cử chỉ, chuột ảo (nút trái, phải, con lăn), bàn phím ảo, bàn phím rời, chuột hoặc bàn di chuột.
- Chữ sao chép trên máy tính tự sang thiết bị (tắt được trong Cài đặt). Chiều ngược lại: nút Dán sang máy tính.
- Gửi tệp, ảnh, video vào thư mục Tải về của máy tính. Tệp sao chép trên máy tính hiện nút Tải về.
- Đánh thức máy đang ngủ: giữ vào máy trong danh sách, chọn Đánh thức. Cần một máy khác đang bật Xremote ở cùng mạng và kết nối qua Tailscale, vì iOS không tự gửi được tín hiệu này. Máy cần đánh thức phải từng kết nối thành công với app.

## Cần có

- Xcode 27 trở lên, `brew install xcodegen`
- iPhone hoặc iPad chạy iOS 17 trở lên. Chưa chạy được trên trình giả lập, vì repo chỉ tải phần WebRTC dành cho iPhone.

## Chạy

```bash
python3 scripts/fetch-webrtc-ios-slice.py        # tải WebRTC vào Frameworks/, chỉ cần một lần
xcrun devicectl list devices                     # lấy mã thiết bị
scripts/run-on-iphone.sh <mã-thiết-bị>           # build, cài, mở app và in log
scripts/run-on-iphone.sh <mã-thiết-bị> -connect <địa-chỉ-máy>   # mở thẳng một máy, chỉ ở bản Debug
```

`Xremote.xcodeproj` do `project.yml` sinh ra: sửa `project.yml`, rồi chạy `xcodegen generate`.

## Kiểm thử

```bash
cd Packages/RemoteCore && swift test
```

## Phát hành

Xem [cách đưa lên TestFlight](docs/testflight.md).

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `Packages/RemoteCore` | Giao thức: khung điều khiển, địa chỉ, HTTP, chỉnh SDP, tính toán vùng hiển thị. Không phụ thuộc giao diện |
| `App/Session` | Phiên kết nối, WebRTC, hiển thị hình, màn điều khiển |
| `App/Input` | Cử chỉ, con trỏ, chuột, bàn phím |
| `App/Transfer` | Gửi và nhận tệp |
| `App/Hosts` | Danh sách máy, thêm máy, quét QR |
| `App/Settings` | Cài đặt |
| `App/Tailscale` | Trạng thái Tailscale, bật tắt qua Phím tắt, dẫn tới App Store khi chưa cài |
| `App/Guide` | Hướng dẫn cử chỉ có hình động |
| `App/Design` | Màu, kiểu nút và các hình minh hoạ động dùng chung (tự vẽ; đứng yên khi bật Giảm chuyển động) |
