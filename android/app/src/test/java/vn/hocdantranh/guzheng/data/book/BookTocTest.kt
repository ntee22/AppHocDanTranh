package vn.hocdantranh.guzheng.data.book

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class BookTocTest {
    private val json = """
        [{"title":"Lời nói đầu","page":1,"level":"item"},
         {"title":"Bài học thứ nhất","page":11,"level":"lesson"},
         {"title":"Sứ Thanh Hoa","page":25,"level":"item"}]
    """.trimIndent()

    @Test fun parsesEntries() {
        val entries = BookToc.parse(json)
        assertEquals(3, entries.size)
        assertEquals(TocEntry("Bài học thứ nhất", 11, TocLevel.LESSON), entries[1])
    }

    @Test fun currentIsTheLastEntryAtOrBeforeThePage() {
        val entries = BookToc.parse(json)
        assertEquals("Bài học thứ nhất", BookToc.current(entries, 24)?.title)
        assertEquals("Sứ Thanh Hoa", BookToc.current(entries, 25)?.title)
        assertNull(BookToc.current(emptyList(), 5))
    }

    @Test fun badJsonGivesNoEntries() {
        assertTrue(BookToc.parse("not json").isEmpty())
    }
}
