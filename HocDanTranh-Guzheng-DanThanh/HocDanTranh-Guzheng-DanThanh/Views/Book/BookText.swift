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
            return isEnglish ? "This book is on 3 devices and changed devices in the last 30 days. Try again later or contact support."
                             : "Sách này đang dùng trên 3 thiết bị và vừa đổi máy trong 30 ngày qua. Bạn thử lại sau hoặc liên hệ hỗ trợ."
        default:
            return isEnglish ? "This page could not be opened. Please try again."
                             : "Chưa mở được trang này. Bạn thử lại nhé."
        }
    }


    /// Why a purchased book did not open. A refusal is always named, even right after buying or restoring.
    static func openingMessage(for error: Error, justBought: Bool) -> String {
        switch error {
        case PlaybackError.notPurchased, PlaybackError.tooManyDevices:
            return message(for: error)
        case _ where justBought:
            return isEnglish ? "Purchase complete. The book will load when you are back online."
                             : "Đã mua thành công. Sách sẽ tải lại khi có kết nối."
        case BookPageError.offline:
            return isEnglish ? "Connect to the internet once to download the book."
                             : "Bạn cần có mạng trong lần mở đầu tiên để tải sách về máy."
        default:
            return message(for: error)
        }
    }
}
