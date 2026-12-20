import SwiftUI

/// What fingers can do on the remote screen.
enum ScreenGesture: String, Identifiable {
    case move, click, pointAndClick, rightClick, drag, zoom, movePicture, scrollTwo, scrollOne, keyboard
    var id: Self { self }

    static func available(in mode: PointerMode, showsMouse: Bool) -> [ScreenGesture] {
        switch mode {
        case .trackpad: [.move, .click, .keyboard, .zoom, showsMouse ? .movePicture : .scrollTwo, .drag, .rightClick]
        case .touch: [.pointAndClick, .scrollOne, .keyboard, .zoom, .movePicture, .drag, .rightClick]
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .move: "Di chuyển con trỏ"
        case .click, .pointAndClick: "Bấm chuột"
        case .rightClick: "Bấm chuột phải"
        case .drag: "Kéo thả"
        case .zoom: "Phóng to, thu nhỏ"
        case .movePicture: "Di chuyển hình"
        case .scrollTwo, .scrollOne: "Cuộn trang"
        case .keyboard: "Bật, tắt bàn phím"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .move: "Kéo một ngón ở bất kỳ đâu trên màn hình."
        case .click: "Chạm một lần. Máy tính bấm tại vị trí con trỏ."
        case .pointAndClick: "Chạm đúng chỗ bạn muốn bấm."
        case .rightClick: "Chạm hai ngón cùng lúc."
        case .drag: "Giữ một ngón tới khi máy rung, rồi kéo."
        case .zoom: "Chụm hoặc mở hai ngón."
        case .movePicture: "Kéo hai ngón cùng chiều khi hình đang phóng to."
        case .scrollTwo: "Kéo hai ngón lên hoặc xuống."
        case .scrollOne: "Kéo một ngón lên hoặc xuống."
        case .keyboard: "Chạm hai lần vào chỗ nhập chữ. Chạm hai lần nữa để ẩn."
        }
    }
}
