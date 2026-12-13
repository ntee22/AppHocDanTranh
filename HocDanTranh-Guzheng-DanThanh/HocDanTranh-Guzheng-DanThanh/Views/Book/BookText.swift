import Foundation

/// Reader wording used outside SwiftUI, in the language chosen in Settings.
enum BookText {
    static var isEnglish: Bool { UserDefaults.standard.string(forKey: "appLanguage") == "en" }

    static var retry: String { isEnglish ? "Try again" : "Thử lại" }
    static func page(_ number: Int) -> String { isEnglish ? "Page \(number)" : "Trang \(number)" }

    static func message(for error: Error) -> String {
        switch error {
        case BookPageError.offline:
            return isEnglish ? "No connection. This page has not been downloaded yet."
                             : "Đang mất mạng và trang này chưa được tải về máy."
        case PlaybackError.notPurchased:
            return isEnglish ? "The App Store has not confirmed this purchase. Open Settings and restore purchases."
                             : "App Store chưa xác nhận giao dịch mua sách. Bạn vào Cài đặt, bấm Khôi phục giao dịch nhé."
        case PlaybackError.tooManyDevices:
            return isEnglish ? "This book is already used on 3 devices. Contact support if you changed devices."
                             : "Sách này đã dùng trên 3 thiết bị. Liên hệ hỗ trợ nếu bạn đổi máy."
        default:
            return isEnglish ? "This page could not be opened. Please try again."
                             : "Chưa mở được trang này. Bạn thử lại nhé."
        }
    }
}
