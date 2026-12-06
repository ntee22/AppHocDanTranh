package vn.hocdantranh.guzheng.data.video

import org.junit.Assert.assertEquals
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertNull
import org.junit.Test

class VideoThumbnailsTest {

    @Test
    fun `extracts the id from a standard watch url`() {
        assertEquals("dQw4w9WgXcQ", extractYouTubeId("https://www.youtube.com/watch?v=dQw4w9WgXcQ"))
    }

    @Test
    fun `extracts the id from a short url and drops the si suffix`() {
        assertEquals(
            "VGqJwQPjA3g",
            extractYouTubeId("https://youtu.be/VGqJwQPjA3g?si=bUa_4EuFM-eeDlkM"),
        )
    }

    @Test
    fun `extracts the id from a shorts url`() {
        assertEquals("abcdefghijk", extractYouTubeId("https://www.youtube.com/shorts/abcdefghijk"))
    }

    @Test
    fun `returns null for a url with no id`() {
        assertNull(extractYouTubeId("https://www.tiktok.com/@danthanhdantranh/video/7596276865115966727"))
    }

    @Test
    fun `returns null when the id is too short`() {
        assertNull(extractYouTubeId("https://youtu.be/tooshort"))
    }

    @Test
    fun `builds the youtube thumbnail url`() {
        assertEquals(
            "https://img.youtube.com/vi/VGqJwQPjA3g/mqdefault.jpg",
            youTubeThumbnailUrl("VGqJwQPjA3g"),
        )
    }

    private fun item(source: VideoSource, url: String, thumbnail: String? = null) = VideoItem(
        id = "id", title = "t", url = url, source = source,
        category = VideoCategory.SONGS, order = 0, thumbnailUrl = thumbnail,
    )

    @Test
    fun `a tiktok item without a stored thumbnail has no cover`() = runBlocking {
        assertNull(DefaultThumbnailResolver.resolve(item(VideoSource.TIKTOK, "https://www.tiktok.com/@a/video/1")))
    }

    @Test
    fun `a stored thumbnail wins over the derived one`() = runBlocking {
        val stored = "https://example.com/cover.jpg"
        assertEquals(
            stored,
            DefaultThumbnailResolver.resolve(item(VideoSource.YOUTUBE, "https://youtu.be/VGqJwQPjA3g", stored)),
        )
    }

    @Test
    fun `a youtube item derives its cover from the url`() = runBlocking {
        assertEquals(
            "https://img.youtube.com/vi/VGqJwQPjA3g/mqdefault.jpg",
            DefaultThumbnailResolver.resolve(item(VideoSource.YOUTUBE, "https://youtu.be/VGqJwQPjA3g")),
        )
    }
}
