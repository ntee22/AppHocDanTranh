package vn.hocdantranh.guzheng.ui.book

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class PageBitmapsTest {
    @Test fun twoViewsAskingForTheSamePageLoadItOnce() = runTest {
        val pages = PageBitmaps<String>(capacity = 4)
        val gate = CompletableDeferred<Unit>()
        var loads = 0
        val loader: suspend () -> String = { loads++; gate.await(); "page 5" }
        val first = async { pages.get("own-5", loader) }
        val second = async { pages.get("own-5", loader) }
        testScheduler.runCurrent()
        gate.complete(Unit)
        assertEquals("page 5", first.await())
        assertEquals("page 5", second.await())
        assertEquals(1, loads)
        assertEquals("page 5", pages.peek("own-5"))
    }

    @Test fun aFailedLoadIsTriedAgainNextTime() = runTest {
        val pages = PageBitmaps<String>(capacity = 4)
        runCatching { pages.get("own-1") { error("offline") } }
        assertEquals("page 1", pages.get("own-1") { "page 1" })
    }

    @Test fun aViewStillWaitingLoadsThePageItselfWhenTheFirstOneGoesAway() = runTest {
        val pages = PageBitmaps<String>(capacity = 4)
        val never = CompletableDeferred<Unit>()
        val first = async { pages.get("own-7") { never.await(); "never" } }
        testScheduler.runCurrent()
        val second = async { pages.get("own-7") { "page 7" } }
        testScheduler.runCurrent()
        first.cancel()
        assertEquals("page 7", second.await())
    }
}
