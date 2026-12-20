# Giao thức client Xremote, phiên bản 1

Tài liệu cho người viết app iOS điều khiển máy tính chạy Xremote (hoặc TailRemote gốc). Chỉ cần tài liệu này và [test-vectors.json](../Packages/RemoteCore/Tests/RemoteCoreTests/Resources/test-vectors.json) để viết client.

- Đối chiếu với: nhánh `feat/vietnamese-locale`, gốc TailRemote v2.3.2, ngày 20/12/2026.
- **Không mở, chép hay chuyển ngữ mã TailRemote khi viết app iOS.** Thiếu thông tin thì bổ sung vào tài liệu này trước, rồi viết mã theo tài liệu.
- "PHẢI" là điều host kiểm tra hoặc phụ thuộc vào. "NÊN" là khuyến nghị cho client.
- Máy chủ không công bố số phiên bản giao thức. Client dò khả năng qua `/api/status`, bỏ qua trường lạ và chịu được trường thiếu.

## 1. Luồng kết nối

1. Có địa chỉ host (nhập tay, quét QR hoặc máy đã lưu).
2. `GET /api/device` để xác nhận đúng loại host. Trong LAN, đăng nhập trước (mục 3).
3. `GET /api/status` để lấy màn hình, codec và tình trạng quyền.
4. Tạo peer connection, hai data channel và một transceiver video. Tạo offer.
5. Chờ thu thập ICE xong, rồi `POST /api/offer`. Nhận `sessionID` và SDP answer.
6. Có khung hình đầu tiên thì gửi `video-ready` qua kênh `input`.
7. Kết thúc: thả phím và nút chuột, `DELETE /api/sessions/{id}`, đóng peer connection.

## 2. Hai đường kết nối

| | Tailscale | LAN (Direct) |
|---|---|---|
| Địa chỉ | `https://<tên-máy>.<tailnet>.ts.net:7443` | `http://<IPv4>:7444` (cổng đổi được, từ 1024) |
| Mã hóa HTTP | Có, chứng chỉ hợp lệ | **Không** |
| Xác thực | Do tailnet, không cần mã | Mã 6 ký tự |
| Bật mặc định | Có | Không |
| ICE | Chỉ nhận địa chỉ Tailscale | Nhận mọi địa chỉ |

- Đường Tailscale PHẢI dùng đúng tên miền host công bố. Gọi bằng IP `100.x` sẽ nhận `403 Unknown host.`
- Hình, tiếng và điều khiển luôn mã hóa bằng DTLS/SRTP, kể cả trong LAN. Nhưng trong LAN, mã truy cập và SDP đi qua HTTP trần, nên người nghe lén hoặc chen giữa trong mạng có thể chiếm phiên. App PHẢI cảnh báo điều này.

## 3. Đăng nhập LAN

Mã gồm 6 ký tự trong bảng `0123456789ABCDEFGHJKMNPQRSTVWXYZ`. Host bỏ qua khoảng trắng, dấu gạch ngang và hoa thường; `O` được hiểu là `0`, `I` và `L` là `1`. Cài đặt cũ có thể dùng mã dài hơn: khi đó gửi nguyên văn, không chuẩn hóa.

```http
POST /api/auth
Origin: http://192.168.1.20:7444
Content-Type: application/json

{"token":"7K3QXD"}
```

- `200 {"ok":true}` kèm `Set-Cookie: tr_direct=…`. Gửi lại cookie này ở mọi yêu cầu `/api/*`.
- Giá trị cookie chính là mã truy cập. Lưu trong Keychain, không ghi log.
- `401 {"authRequired":true}`: sai mã, hoặc mã đã bị đổi. Hỏi lại mã.
- `429` kèm `Retry-After` (giây): sai 5 lần trong 60 giây. PHẢI chờ, không tự thử lại.

Dạng liên kết và QR cần nhận:

| Dạng | Ví dụ |
|---|---|
| QR | `HTTP://192.168.1.20:7444/T/7K3QXD` |
| Liên kết | `http://192.168.1.20:7444/t/7K3QXD` |
| Mã dài | `http://192.168.1.20:7444/?token=…` |
| Tailscale | `https://may-a.example.ts.net:7443/` |

Phân tích URL ngay trong app rồi gọi `/api/auth`, không tải trang đó. Scheme không phân biệt hoa thường.

## 4. Quy tắc HTTP chung

- Mọi yêu cầu khác GET PHẢI có `Origin` bằng đúng `scheme://host:port` của địa chỉ đang gọi. Thiếu hoặc lệch sẽ nhận `403`. `URLSession` không tự thêm header này.
- Không gửi `Tailscale-Funnel-Request`, `X-Forwarded-For` hay `X-TailRemote-Local`.
- Thân JSON tối đa 512 KB.
- Lỗi có dạng `{"error": "…", "code": "…", "authRequired": true}`; hai trường sau có thể vắng. `error` là tiếng Anh và khác nhau giữa các host, nên **rẽ nhánh theo mã HTTP và `code`**, không theo `error`.

| Mã | Ý nghĩa | Client làm gì |
|---|---|---|
| 400 | Yêu cầu sai | Dừng, báo lỗi |
| 401 | Chưa đăng nhập hoặc mã đã đổi | Hỏi lại mã |
| 403 | Sai `Origin`, sai tên miền, hoặc không phải chủ phiên | Dừng |
| 404 | Phiên, màn hình hoặc API không còn | Phiên: kết nối lại. Màn hình: tải lại danh sách |
| 409, `code` = `reverse-control` | Host đang điều khiển ngược lại thiết bị này | Hỏi người dùng (mục 6) |
| 409 khác | Ví dụ tự kết nối vào chính mình | Dừng, báo lỗi |
| 429 | Nhập sai mã nhiều lần, hoặc host hết chỗ | Chờ theo `Retry-After` nếu có |
| 503 | Tailscale đang nối lại | Thử lại sau `Retry-After` |

## 5. Thông tin host

### `GET /api/device`

```json
{"service":"tailremote","name":"MacBook","deviceType":"laptop","viewing":false,
 "lan":[{"ip":"192.168.1.22","mac":"AA:BB:CC:DD:EE:FF","broadcast":"192.168.1.255","subnet":"192.168.1.0/24"}]}
```

`service` PHẢI là `"tailremote"`; Xremote giữ nguyên giá trị này để tương thích. `lan` chỉ có qua Tailscale, dùng cho Wake-on-LAN.

### `GET /api/status`

| Trường | Kiểu | Ghi chú |
|---|---|---|
| `name`, `platform` | chuỗi | `platform`: `macos`, `windows`, `linux` |
| `displays` | mảng | Xem dưới |
| `codecs` | mảng | `"H265"`, `"H264"` |
| `sameDevice` | bool | `true` thì không cho kết nối |
| `screenRecording` | bool | `false`: host không thu được hình |
| `accessibility` | bool | `false`: xem được nhưng không điều khiển được |
| `sessions`, `connections` | mảng, số | Phiên đang mở |
| `update` | object | Có `current` là phiên bản host |
| `networkError`, `displayError` | chuỗi hoặc null | Hiện khi kết nối lỗi |
| `wakeablePeers` | mảng | Máy đang tắt mà host này đánh thức được; có thể vắng |

Mỗi màn hình:

```json
{"id":"37d8832a-…","name":"Built-in Retina Display","width":1470,"height":918,
 "pixelWidth":2940,"pixelHeight":1836,"refreshRate":60,"primary":true,"isVirtual":false}
```

`id` là chuỗi mờ, không tự phân tích. Chọn mặc định: màn hình dùng lần trước nếu còn, rồi tới màn có `primary`, rồi tới màn đầu tiên. Danh sách rỗng thì báo "Không có màn hình".

## 6. Mở phiên: `POST /api/offer`

| Trường | Bắt buộc | Giá trị |
|---|---|---|
| `sdp` | Có | SDP offer đã chứa ICE candidate |
| `displayID` | Có | `id` màn hình. Chú ý chữ `ID` viết hoa |
| `fps` | Có | Số nguyên 30, 60, 90 hoặc 120 |
| `audio` | Có | bool |
| `clientId` | Nên có | 8–64 ký tự `[A-Za-z0-9_-]`, tạo một lần cho mỗi máy rồi lưu lại |
| `showCursor` | Không | `false`: con trỏ không vẽ vào hình (mục 8) |
| `maxBitrateMbps` | Không | Số nguyên 1–50. Tiết kiệm dữ liệu: 3. Mặc định 25 trên macOS, 50 trên Windows và Linux |
| `codec` | Không | `H264` hoặc `H265`, chỉ khi người dùng ép codec |
| `preferredCodec` | Không | Như trên, dùng khi để tự động |
| `hevcLevel` | Không | `level-id` mà máy giải mã được: 90, 93, 120, 123, 150, 153, 156, 180, 183, 186 |
| `maxWidth`, `maxHeight` | Không | Đi theo cặp, mỗi số từ 320 tới 16384 |
| `switchDirection` | Không | `true` để giành lại quyền sau lỗi `reverse-control` |

Gửi đúng kiểu JSON: số nguyên không có phần thập phân, bool không viết thành 0/1.

Trả về `{"sessionID":"…","sdp":"…"}`. Dùng `sdp` làm remote description kiểu `answer`.

- **`reverse-control`:** hỏi người dùng. Nếu họ đồng ý thì gửi lại offer mới với `switchDirection: true`. Chỉ có ở đường Tailscale.
- **Một người xem:** phiên mới đẩy các phiên có `clientId` khác ra, kể cả phiên không có `clientId`. Phiên cũ có **cùng** `clientId` không bị đóng, nên client PHẢI tự `DELETE` phiên cũ khi kết nối lại.
- **Hủy giữa chừng:** nếu người dùng hủy khi chưa có answer, vẫn chờ phản hồi và `DELETE` phiên vừa tạo.

### API của phiên

| Yêu cầu | Thân | Tác dụng |
|---|---|---|
| `DELETE /api/sessions/{id}` | | Đóng. Trả 200 cả khi phiên không còn |
| `POST /api/sessions/{id}/stream` | `fps`, `updateBitrate`, `maxBitrateMbps` | Đổi chất lượng, không đàm phán lại |
| `POST /api/sessions/{id}/display` | `displayId`, thêm các trường của `/stream` | Đổi màn hình trong cùng phiên |
| `POST /api/sessions/{id}/audio` | `sdp` | Đàm phán lại âm thanh, trả `{"sdp":"…"}` |
| `GET /api/sessions/{id}/stats` | | Số liệu bộ mã hóa phía host |

- Ở `/display`, trường tên là `displayId` (chữ `d` thường), **khác** `displayID` của `/api/offer`.
- `maxBitrateMbps` chỉ có tác dụng khi `updateBitrate` là `true`. Khi đó, bỏ trống hoặc `null` là trở về mặc định.
- Chỉ địa chỉ IP đã mở phiên mới gọi được các API này. Điện thoại đổi mạng trong LAN sẽ nhận `403`: mở phiên mới.

## 7. WebRTC

### Cấu hình offer

- `iceServers` rỗng. Không có STUN hay TURN.
- **Không có trickle ICE.** Chờ `iceGatheringState == complete` rồi mới gửi `localDescription`. NÊN giới hạn khoảng 2 giây, sau đó gửi những gì đã có.
- Unified Plan, BUNDLE, rtcp-mux. DTLS dùng vân tay SHA-256. Để `a=setup:actpass` (mặc định); host macOS từ chối `passive`.
- Một transceiver video `recvonly`. Thêm transceiver audio `recvonly` nếu bật tiếng.
- Answer chứa sẵn candidate UDP của host. Không có TCP.
- Đường Tailscale chỉ chạy khi iPhone bật Tailscale. Candidate thuộc `100.64.0.0/10` hoặc `fd7a:115c:a1e0::/48`; app không được lọc mất giao diện VPN.

### Video

- H.264 PHẢI có `packetization-mode=1`. Host ưu tiên High, rồi Main, rồi Constrained Baseline; cùng profile thì chọn level cao hơn.
- `profile-level-id` và `level-id` trong offer giới hạn độ phân giải host gửi. Nếu offer chỉ ghi level 3.1, hình bị thu về khoảng 720p. Nâng level trong offer theo khả năng giải mã thật của máy.
- Host chỉ chọn H.265 khi offer có H.265 **và** `codec` hoặc `preferredCodec` là `H265`. Thứ tự codec trong SDP không quyết định.
- Codec thật nằm trong answer. NÊN hiển thị theo answer, không theo yêu cầu.
- Tự động: chọn H.265 khi host có H.265 và iPhone giải mã phần cứng được. Nếu nhận đủ gói mà hai phiên liền không giải được khung nào, chuyển sang `preferredCodec: "H264"`.
- Kích thước hình có thể đổi giữa phiên. Tính lại vùng hiển thị theo từng thay đổi.

### Âm thanh

Opus 48 kHz. Thêm `stereo=1` vào `fmtp` của Opus để nhận stereo. Bật tiếng giữa phiên: thêm transceiver audio, tạo offer mới, gửi tới `/audio`, rồi áp dụng answer. Chỉ chạy một lần đàm phán tại một thời điểm.

### Data channel

Client tạo cả hai kênh **trước** khi tạo offer:

| Nhãn | Cấu hình | Dùng cho |
|---|---|---|
| `input` | Tin cậy, có thứ tự | Nút, phím, cuộn, văn bản, lệnh và mọi tin từ host |
| `mouse` | `ordered: false`, `maxRetransmits: 0` | Chỉ di chuột khi không giữ nút |

Nhãn phải đúng từng chữ. Nếu `mouse` chưa mở thì gửi di chuột qua `input`.

## 8. Điều khiển

### Khung nhị phân

Mọi số là little-endian. Độ dài PHẢI khớp chính xác, sai thì host bỏ khung mà không báo.

| Mã | Khung | Độ dài | Bố cục sau byte mã |
|---|---|---|---|
| `01` | Di chuột | 10 | `mods u8, x u16, y u16, seq u32` |
| `02` | Nhấn nút | 11 | `mods u8, button u8, x u16, y u16, seq u32` |
| `03` | Nhả nút | 11 | Như `02` |
| `04` | Cuộn | 15 | `mods u8, flags u8, x u16, y u16, dx f32, dy f32` |
| `05` | Nhấn phím | 4 + n | `mods u8, repeat u8, n u8, code UTF-8` |
| `06` | Nhả phím | 4 + n | Như `05` |

- **Tọa độ:** chuẩn hóa theo hình nhận được, gốc ở trên bên trái. `u16 = round(clamp(v, 0, 1) × 65535)`, nửa làm tròn lên. Trừ phần viền đen trước khi chuẩn hóa.
- **`mods`:** 1 Shift, 2 Control, 4 Option/Alt, 8 Command/Windows, 16 Caps Lock. Cộng các bit.
- **`button`:** 0 trái, 1 giữa, 2 phải, 3 lùi, 4 tiến.
- **`seq`:** một bộ đếm chung cho `01`, `02`, `03` trên cả hai kênh. Bắt đầu từ 1, tăng 1 mỗi khung, tràn thì về 1 và bỏ qua 0. Host bỏ khung di chuột có `seq` cũ hơn. Khung nút luôn được xử lý.
- **`flags` của cuộn:** bit 0 là đơn vị điểm ảnh (0 là dòng), bit 1 là có tọa độ. Thường gửi 3.
- **`dx`, `dy`:** dương là cuộn sang phải và xuống dưới, như sự kiện `wheel` của web. PHẢI là số hữu hạn.
- **Nhấp đúp:** host tự nhận ra khi hai lần nhấn cùng nút cách nhau dưới 0,48 giây và gần 5 điểm. Client chỉ gửi nhấn, nhả, nhấn, nhả.

### Phím

`code` là tên **vị trí phím** theo chuẩn W3C UI Events (`KeyboardEvent.code`), không phải ký tự. Tên lạ bị bỏ qua. Nhóm dùng được:

- `KeyA`–`KeyZ`, `Digit0`–`Digit9`, `F1`–`F12`
- `Enter`, `Tab`, `Space`, `Backspace`, `Delete`, `Escape`, `CapsLock`
- `ArrowLeft`, `ArrowRight`, `ArrowUp`, `ArrowDown`, `Home`, `End`, `PageUp`, `PageDown`
- `ShiftLeft`, `ControlLeft`, `AltLeft`, `MetaLeft` và bản `Right`
- `Minus`, `Equal`, `BracketLeft`, `BracketRight`, `Backslash`, `Semicolon`, `Quote`, `Backquote`, `Comma`, `Period`, `Slash`

Với phím bổ trợ, gửi cả khung phím lẫn bit `mods`. Ví dụ ⌘C: nhấn `MetaLeft` (mods 8), nhấn `KeyC` (8), nhả `KeyC` (8), nhả `MetaLeft` (0). Windows chỉ dựa vào khung phím, nên không được bỏ khung của phím bổ trợ.

### Văn bản từ bàn phím iOS

```json
{"type":"text","text":"Tiếng Việt"}
```

Gửi dạng chuỗi UTF-8 qua `input`, mỗi tin tối đa 1.024 đơn vị UTF-16 và không cắt giữa một ký tự. Dùng cho chữ có dấu, emoji và mọi thứ không có vị trí phím.

- Chỉ gửi khi bộ gõ iOS đã chốt chữ. Nếu bộ gõ sửa chữ đã gửi, gửi `Backspace` đủ số ký tự rồi gửi lại.
- Xuống dòng và tab gửi bằng phím `Enter`, `Tab`.
- **Host Linux không hỗ trợ `text`** và bỏ qua mà không báo. Với Linux, gửi phím cho ký tự ASCII; với chữ có dấu, đặt clipboard rồi gửi lệnh dán.

### Tin khác gửi qua `input`

| Tin | Ý nghĩa |
|---|---|
| `video-ready` | Đã có khung hình đầu tiên. Gửi một lần mỗi phiên |
| `request-keyframe` | Xin khung đầy đủ: khi hình chưa lên, hoặc khi app trở lại |
| `{"type":"magnify","phase":"begin","x":0.5,"y":0.5,"amount":0}` | Bắt đầu chụm. Sau đó `change` với `amount` là mức thay đổi, rồi `end` |
| `{"type":"sas"}` | Ctrl+Alt+Del, chỉ Windows |

Hai tin đầu là chuỗi trần, không phải JSON.

### Thứ tự và nhịp gửi

- Trước khi gửi nút, phím hay cuộn, xử lý xong lệnh di chuột đang chờ. Khung nút mang tọa độ riêng nên luôn đúng chỗ.
- Khi giữ nút (kéo), gửi di chuột qua `input` để không mất điểm.
- Chỉ giữ vị trí mới nhất khi `bufferedAmount > 0`. Gộp các lần cuộn bằng cách cộng `dx`, `dy`.
- `mouse` có thể mất gói: NÊN gửi lại vị trí cuối vài lần trong khoảng 200 ms sau khi dừng, mỗi lần với `seq` mới.
- PHẢI thả mọi phím và nút khi app vào nền, đổi màn hình, hoặc đóng phiên. Host cũng tự thả khi phiên đóng.

### Con trỏ

Với `showCursor: false`, hình không có con trỏ. App tự vẽ ở vị trí cuối đã gửi. Host gửi **hình dạng** con trỏ, không gửi vị trí.

## 9. Tin từ host qua `input`

| Tin | Xử lý |
|---|---|
| `{"type":"cursor-shape","cursor":"text"}` | Đổi hình con trỏ. Tên theo CSS; tên lạ dùng `default` |
| `{"type":"cursor-embedded","embedded":true}` | Con trỏ đã nằm trong hình: ẩn con trỏ của app. `false` thì hiện lại |
| `display-configuration-changed` | Tải lại `/api/status`. Màn hình đang xem mất thì chọn màn khác |
| `direction-switched` | Host giành quyền. Dừng, **không** tự nối lại |
| `session-replaced` | Thiết bị khác đã vào. Dừng, **không** tự nối lại |
| `{"type":"clipboard-text","text":"…"}` | Clipboard host đổi. Nếu có `"fetch":true` thì lấy bằng `GET /api/clipboard` |
| `{"type":"clipboard-file","name":"…","size":1,"token":"…"}` | Tệp vừa sao chép; nhiều tệp thì có mảng `files` |
| `{"type":"clipboard-rich"}` | Nội dung không lấy được dạng chữ |
| `{"type":"host-update-state","update":{…}}` | Host đang cập nhật; có thể mất kết nối tạm thời |
| `{"type":"sas-result","ok":false}` | Windows từ chối Ctrl+Alt+Del |

Một số tin là chuỗi trần, một số là JSON: thử JSON khi tin bắt đầu bằng `{`. Bỏ qua tin lạ. Nội dung từ host là dữ liệu không tin cậy: không tự mở tệp hay liên kết.

## 10. Mất kết nối

- Host đóng phiên nếu bắt tay quá 15 giây, hoặc sau khoảng 7,5 giây không có phản hồi RTCP hay tin nào. iOS treo app ở nền nên phiên thường mất: đóng chủ động khi vào nền lâu, nối lại khi trở ra.
- Trạng thái `disconnected`: chờ 1,5 giây rồi mới nối lại. `failed`: nối lại ngay.
- Nối lại là tạo peer connection, offer và phiên mới. Không có ICE restart. Giãn cách tăng dần và có giới hạn số lần.
- Không tự nối lại với mọi lỗi 4xx, `direction-switched`, `session-replaced`, hoặc khi người dùng tự ngắt.
- Kết nối xong mà 1,5 giây chưa có hình: gửi `request-keyframe`. Thêm khoảng 2,5 giây vẫn chưa có: mở phiên mới, tối đa 2 lần.

## 11. Ngoài bản iOS đầu tiên

| API | Ghi chú |
|---|---|
| `GET /api/clipboard` | `{"text":"…"}` |
| `POST /api/clipboard` | `{"text":"…"}`, tối đa 2 MB |
| `POST /api/files/upload` | Thân là nội dung tệp. `X-Filename` mã hóa phần trăm, `X-Destination: downloads` |
| `GET /api/files/download?token=…` | Token từ `clipboard-file`; 404 khi hết hạn |
| `POST /api/wake` | `{"mac":"…","broadcast":"…"}`, chỉ qua Tailscale |
| `POST /api/displays`, `POST /api/displays/{id}/mode` | `width`, `height`, `hiDPI`; `{"restore":true}` để trả lại |

`POST /api/clipboard` cần có sớm nếu hỗ trợ gõ tiếng Việt cho host Linux. Không gọi `/api/direct`, `/api/settings`, `/api/peers`, `/api/update/check`: chỉ dành cho chính máy host. App iOS cũng không liệt kê được máy trong tailnet qua host, nên bản đầu dùng danh sách đã lưu.

### Clipboard

- `clipboard-text` đến khi clipboard của host **thay đổi**, không gửi lại nội dung có sẵn lúc mở phiên. Nội dung trên 64 KB chỉ có `"fetch": true`.
- Host không báo nội dung mà ứng dụng đánh dấu là bí mật (ví dụ trình quản lý mật khẩu).
- Để dán từ điện thoại: `POST /api/clipboard`, chờ 200, rồi gửi phím dán (`MetaLeft`+`KeyV` trên macOS, `ControlLeft`+`KeyV` trên Windows và Linux).

### Gửi tệp: `POST /api/files/upload`

| Header | Giá trị |
|---|---|
| `X-Filename` | Tên tệp, mã hóa phần trăm theo UTF-8 |
| `X-Destination` | `downloads` |
| `Content-Type` | `application/octet-stream` |

Mỗi yêu cầu một tệp, thân là nội dung thô, có `Content-Length`. Trả `{"name","path","destination","size"}`; `name` có thể khác tên đã gửi khi trùng tên. So `size` với số byte đã gửi. Host tự giới hạn tốc độ để không làm giật hình, nên thời gian chờ phải tính theo lúc không có tiến triển, không theo tổng thời gian. Gửi dở dang thì host xóa tệp.

### Nhận tệp

`clipboard-file` có `name`, `size`, `token` của tệp đầu tiên. Nếu có nhiều tệp thì thêm `files`, mỗi phần tử gồm đúng ba trường đó và **đã gồm cả tệp đầu tiên** (tối đa 16). Thư mục và tệp rỗng không được liệt kê. `GET /api/files/download?token=…` trả nội dung thô; 404 khi token hết hạn. Tên tệp là dữ liệu không tin cậy: chỉ giữ phần cuối của đường dẫn.

### Đánh thức máy

Một host đang bật phát gói Wake-on-LAN trong mạng của nó. `mac` và `broadcast` lấy từ `lan` của `/api/device` khi máy cần đánh thức còn bật (chỉ có qua Tailscale), hoặc từ `wakeablePeers` (`id`, `name`, `mac`, `broadcast`, `subnet`, có thể có `deviceType`, `lastSeen`) của host đang bật. Trả 200 nghĩa là đã phát gói, không phải máy đã thức. iOS không cho app tự phát gói broadcast nếu thiếu quyền multicast do Apple cấp, nên luôn nhờ một host khác.

## 12. Riêng iOS

- `Info.plist` cần `NSLocalNetworkUsageDescription` cho LAN và `NSCameraUsageDescription` cho quét QR.
- LAN dùng HTTP trần nên vướng App Transport Security. Giữ ngoại lệ ở mức hẹp nhất chạy được. **Chưa kiểm chứng** `NSAllowsLocalNetworking` có đủ cho địa chỉ IP dạng số không: thử trên máy thật.
- Thư viện WebRTC phải có H.265 nếu muốn dùng codec này; nhiều bản dựng sẵn không có. Kiểm tra bằng danh sách codec của bộ giải mã trước khi gửi `preferredCodec: "H265"`.

## 13. Nghiệm thu client

1. Khớp mọi mục trong `test-vectors.json`.
2. Kết nối được host macOS qua Tailscale và qua LAN.
3. Sai mã 5 lần: app chờ, không gửi tiếp.
4. Tắt rồi bật mạng: tự nối lại, host chỉ còn một phiên.
5. Đưa app vào nền khi đang giữ phím hoặc nút: host không bị kẹt phím.
6. Máy thứ hai vào: máy thứ nhất dừng hẳn, hai máy không giành nhau liên tục.
7. Gõ `Tiếng Việt 👋` ra đúng trên macOS và Windows.
