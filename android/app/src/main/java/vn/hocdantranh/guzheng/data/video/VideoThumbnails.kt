package vn.hocdantranh.guzheng.data.video

private const val YOUTUBE_ID_LENGTH = 11

/**
 * Pulls the 11-character video id out of a YouTube URL.
 *
 * Taking exactly [YOUTUBE_ID_LENGTH] characters is what strips the `?si=...` suffix the
 * live Firestore documents carry on their `youtu.be` short links.
 */
fun extractYouTubeId(url: String): String? {
    for (marker in listOf("v=", "youtu.be/", "/shorts/")) {
        val start = url.indexOf(marker)
        if (start == -1) continue
        val id = url.substring(start + marker.length).take(YOUTUBE_ID_LENGTH)
        if (id.length == YOUTUBE_ID_LENGTH) return id
    }
    return null
}

fun youTubeThumbnailUrl(id: String): String = "https://img.youtube.com/vi/$id/mqdefault.jpg"

/** Resolves a video to an image URL that Coil can load. */
interface ThumbnailResolver {
    suspend fun resolve(item: VideoItem): String?
}

/**
 * A stored `thumbnail` wins; otherwise YouTube thumbnails come straight from the URL.
 *
 * TikTok has none: its oembed endpoint stopped returning `thumbnail_url` (late 2026), so
 * there is nothing to look up and the card shows its "Video TikTok" placeholder instead.
 */
object DefaultThumbnailResolver : ThumbnailResolver {
    override suspend fun resolve(item: VideoItem): String? = item.thumbnailUrl ?: when (item.source) {
        VideoSource.YOUTUBE -> extractYouTubeId(item.url)?.let(::youTubeThumbnailUrl)
        VideoSource.TIKTOK -> null
    }
}
