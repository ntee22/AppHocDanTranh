package vn.hocdantranh.guzheng

/**
 * Compile-time feature switches.
 *
 * Deliberately not remote: Google Play and Apple both treat a feature enabled from a server
 * after review as a policy risk (Apple guideline 2.3.1), and selling the course needs store
 * setup plus a new release anyway.
 */
object FeatureFlags {
    /**
     * Paid lessons (8–16, product [vn.hocdantranh.guzheng.data.billing.BillingProducts.COURSE_BASIC]).
     *
     * While false: Play Billing never connects, paid lessons read "Coming soon", and no price,
     * buy button, purchase sheet or restore row is reachable anywhere.
     *
     * On since 1.4.0 for the premium song `song_suthanhhoa_combo`. Lessons 8–16 have no video
     * yet, so they stay "coming soon" and `course_basic_1490k` is not offered.
     * Mirror of iOS `FeatureFlags.iapEnabled`.
     */
    const val IAP_ENABLED = true
}
