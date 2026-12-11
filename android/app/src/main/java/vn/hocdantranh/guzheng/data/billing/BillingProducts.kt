package vn.hocdantranh.guzheng.data.billing

/** Play Console product IDs. Same IDs as the iOS App Store products. */
object BillingProducts {
    /** One-time purchase unlocking lessons 8–16. */
    const val COURSE_BASIC = "course_basic_1490k"

    /** Premium song tutorial (full video + beat). */
    const val SONG_SU_THANH_HOA = "song_suthanhhoa_combo"

    /** Everything priced from Play. */
    val ALL: List<String> = listOf(COURSE_BASIC, SONG_SU_THANH_HOA)

    /** Every product that grants the course. */
    val COURSE_GRANTING: Set<String> = setOf(COURSE_BASIC)
}
