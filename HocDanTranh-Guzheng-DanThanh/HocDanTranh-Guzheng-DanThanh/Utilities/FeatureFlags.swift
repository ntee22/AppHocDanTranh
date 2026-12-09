//
//  FeatureFlags.swift
//  Dan Thanh Guzheng
//
//  Compile-time feature switches.
//

import Foundation

enum FeatureFlags {
    /// Paid lessons 8–16 (product `course_basic_1490k`).
    ///
    /// While false: StoreKit is never queried, paid lessons read "Coming soon", and no
    /// price, buy button, purchase sheet or restore row is reachable — so this build can be
    /// reviewed without any in-app purchase attached.
    ///
    /// Deliberately compile-time, not remote: guideline 2.3.1 forbids enabling hidden
    /// features after review. To sell the course: create the product in App Store Connect,
    /// set this to true, and submit that build together with the IAP for review.
    /// Mirror of Android `FeatureFlags.IAP_ENABLED`.
    ///
    /// DEBUG builds turn it on so purchases can be tested for free with the StoreKit
    /// configuration file (DanThanhStore.storekit). Release builds stay false until the
    /// build that actually ships IAP: flip the `#else` branch by hand for that build only.
    #if DEBUG
    static let iapEnabled = true
    #else
    static let iapEnabled = true   // 1.4.0: first build that sells the Su Thanh Hoa premium song
    #endif
}
