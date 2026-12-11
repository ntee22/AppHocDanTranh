package vn.hocdantranh.guzheng.data.premium

/**
 * A paid song tutorial: a free YouTube trailer, plus a full tutorial video and a backing
 * beat that unlock with an in-app purchase. Mirrors iOS `PremiumSong`.
 *
 * While [vn.hocdantranh.guzheng.FeatureFlags.IAP_ENABLED] is false the buy button reads
 * "coming soon". The product must also exist in Play Console.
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
    /** Play Billing one-time product ID. */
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
    /** What the row says once the song is unlocked (where to find it on the page). */
    val ownedDetail: String,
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
                PremiumInclude(PremiumIncludeIcon.VIDEO, "Video hướng dẫn đầy đủ", "Từng câu nhạc, xem lại không giới hạn", "Đang xem ở khung phía trên"),
                PremiumInclude(PremiumIncludeIcon.SHEET, "Sheet chạy theo nhịp", "Bản nhạc số hiện ngay trên video", "Chạy theo nhịp ngay trong video"),
                PremiumInclude(PremiumIncludeIcon.BEAT, "Nhạc beat để đánh theo", "Tập cùng beat như biểu diễn thật", "Phát ở thẻ Nhạc beat phía trên"),
            ),
            productId = "song_suthanhhoa_combo",
        ),
    )

    fun byId(id: String): PremiumSong? = songs.firstOrNull { it.id == id }
}

/** Whether what Play says this account owns unlocks [song]. */
fun isUnlocked(song: PremiumSong, owned: Set<String>, iapEnabled: Boolean): Boolean =
    iapEnabled && song.productId in owned
