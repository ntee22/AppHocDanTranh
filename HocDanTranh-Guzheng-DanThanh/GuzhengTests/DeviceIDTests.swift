import Foundation
import Testing
@testable import HocDanTranh_Guzheng_DanThanh

/// The id the server counts devices by must outlive deleting and reinstalling the app.
struct DeviceIDTests {
    private final class Memory: DeviceIDStore {
        var value: String?
        func load() -> String? { value }
        func save(_ id: String) { value = id }
    }

    @Test func keepsTheSameIdAfterAReinstall() {
        let keychain = Memory()
        let first = DeviceID.current(store: keychain, vendor: { "VENDOR-A" })
        // Reinstalling gives the app a new vendor id; the keychain item survives.
        let again = DeviceID.current(store: keychain, vendor: { "VENDOR-B" })
        #expect(first == "VENDOR-A")
        #expect(again == "VENDOR-A")
    }

    @Test func startsFromTheVendorIdSoCurrentInstallsKeepTheirPlace() {
        let keychain = Memory()
        #expect(DeviceID.current(store: keychain, vendor: { "VENDOR-A" }) == "VENDOR-A")
        #expect(keychain.value == "VENDOR-A")
    }

    @Test func makesOneUpWhenTheVendorIdIsMissing() {
        let keychain = Memory()
        let id = DeviceID.current(store: keychain, vendor: { nil })
        #expect(!id.isEmpty)
        #expect(DeviceID.current(store: keychain, vendor: { nil }) == id)
    }
}
