import Foundation
import Security
import UIKit

/// Where the device id is kept between installs.
protocol DeviceIDStore {
    func load() -> String?
    func save(_ id: String)
}

/// The id the server counts a purchase's devices by. iOS gives the app a new vendor id after it
/// is deleted and installed again, which used to cost the buyer one of their three places; the
/// keychain item outlives the app, so this one does not change.
enum DeviceID {
    static func current(
        store: DeviceIDStore = KeychainDeviceIDStore(),
        vendor: () -> String? = { UIDevice.current.identifierForVendor?.uuidString }
    ) -> String {
        if let saved = store.load(), !saved.isEmpty { return saved }
        // The vendor id first, so installs the server already knows keep their place.
        let id = vendor() ?? UUID().uuidString
        store.save(id)
        return id
    }
}

/// Kept on this device only: a backup restored onto a new phone counts as a new device.
struct KeychainDeviceIDStore: DeviceIDStore {
    private let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "hocdantranh.purchases",
        kSecAttrAccount: "device-id",
    ]

    func load() -> String? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess,
              let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ id: String) {
        SecItemAdd(query.merging([
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData: Data(id.utf8),
        ]) { $1 } as CFDictionary, nil)
    }
}
