package vn.hocdantranh.guzheng.data.premium

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PremiumAccessTest {
    private val song = PremiumCatalog.songs.first()

    @Test
    fun `only the song's own product unlocks it`() {
        assertTrue(isUnlocked(song, setOf("song_suthanhhoa_combo"), iapEnabled = true))
        assertFalse(isUnlocked(song, setOf("course_basic_1490k"), iapEnabled = true))
        assertFalse(isUnlocked(song, emptySet(), iapEnabled = true))
    }

    @Test
    fun `nothing is unlocked while selling is off`() {
        assertFalse(isUnlocked(song, setOf(song.productId), iapEnabled = false))
    }

    @Test
    fun `server error statuses map to what the buyer can act on`() {
        assertEquals(PlaybackError.TOO_MANY_DEVICES, playbackError("RESOURCE_EXHAUSTED"))
        assertEquals(PlaybackError.NOT_PURCHASED, playbackError("PERMISSION_DENIED"))
        assertEquals(PlaybackError.NOT_PURCHASED, playbackError("UNAUTHENTICATED"))
        assertEquals(PlaybackError.UNAVAILABLE, playbackError("UNAVAILABLE"))
        assertEquals(PlaybackError.UNAVAILABLE, playbackError(""))
    }
}
