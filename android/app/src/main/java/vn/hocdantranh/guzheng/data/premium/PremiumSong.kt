package vn.hocdantranh.guzheng.data.premium

/**
 * A paid song tutorial: a free YouTube trailer, plus a full tutorial video and a backing
 * beat that unlock with an in-app purchase. Mirrors iOS `PremiumSong`.
 *
 * Phase 1 (now): catalogue + trailer only. Nothing is sold yet — the buy button reads
 * "coming soon" until [vn.hocdantranh.guzheng.FeatureFlags.IAP_ENABLED] is on and the
 * product exists in Play Console.
 */
data class PremiumSong(
    val id: String,
    val title: String,
    /** Original title, shown small beside the Vietnamese one. */
    val originalTitle: String,
    /** Free preview on YouTube (a Short). */
    val trailerVideoId: String,
    val description: String,
    /** What the buyer gets, in display order. */
    val includes: List<PremiumInclude>,
    /** Play Billing one-time product ID (not created in Play Console yet). */
    val productId: String,
) {
    /** Portrait cover the YouTube Short exposes at 1080×1920. */
    val coverUrl: String get() = "https://i.ytimg.com/vi/$trailerVideoId/oar2.jpg"
}

enum class PremiumIncludeIcon { VIDEO, SHEET, BEAT }

data class PremiumInclude(
    val icon: PremiumIncludeIcon,
    val title: String,
    val detail: String,
)

/** Content is Vietnamese in both locales, like [vn.hocdantranh.guzheng.data.lesson.LessonCatalog]. */
object PremiumCatalog {
    val songs: List<PremiumSong> = listOf(
        PremiumSong(
            id = "su_thanh_hoa",
            title = "Sứ Thanh Hoa",
            originalTitle = "青花瓷",
            trailerVideoId = "f-XGlH7zils",
            description = "Hướng dẫn đánh trọn bài \"Sứ Thanh Hoa\" trên đàn tranh Guzheng. Cô đi từng câu nhạc, sheet chạy theo nhịp ngay trên video, rồi ghép cả bài với nhạc beat.",
            includes = listOf(
                PremiumInclude(PremiumIncludeIcon.VIDEO, "Video hướng dẫn đầy đủ", "Từng câu nhạc, xem lại không giới hạn"),
                PremiumInclude(PremiumIncludeIcon.SHEET, "Sheet chạy theo nhịp", "Bản nhạc số hiện ngay trên video"),
                PremiumInclude(PremiumIncludeIcon.BEAT, "Nhạc beat để đánh theo", "Tập cùng beat như biểu diễn thật"),
            ),
            productId = "song_suthanhhoa_combo",
        ),
    )

    fun byId(id: String): PremiumSong? = songs.firstOrNull { it.id == id }
}
