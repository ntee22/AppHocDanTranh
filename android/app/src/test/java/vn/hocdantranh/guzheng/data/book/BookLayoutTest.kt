package vn.hocdantranh.guzheng.data.book

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BookLayoutTest {
    private val spread = BookLayout(pageCount = 113, isSpread = true)
    private val single = BookLayout(pageCount = 113, isSpread = false)

    @Test fun spreadShowsFacingPagesWithOddOnTheRight() {
        assertEquals(listOf(50, 51), spread.visiblePages(51))
        assertEquals(listOf(50, 51), spread.visiblePages(50))
    }

    @Test fun pageOneFacesTheInsideCover() {
        assertEquals(listOf(null, 1), spread.visiblePages(1))
    }

    @Test fun singleShowsOnePageAndClamps() {
        assertEquals(listOf(113), single.visiblePages(500))
        assertEquals(listOf(1), single.visiblePages(-3))
    }

    @Test fun trialEndsOnThePaywall() {
        val trial = BookSequence(single, lastReadablePage = 9)
        assertEquals(BookPageContent.Page(9), trial.content(9))
        assertEquals(BookPageContent.Paywall, trial.content(10))
        assertEquals(10, trial.sideAfter(9))
        assertNull(trial.sideAfter(10))
        assertEquals(listOf(10), trial.sides(showing = 40))
    }

    @Test fun ownedSpreadEndsOnTheLastPage() {
        val owned = BookSequence(spread, lastReadablePage = 113)
        assertEquals(listOf(112, 113), owned.sides(showing = 113))
        assertEquals(listOf(0, 1), owned.sides(showing = 1))
        assertEquals(BookPageContent.InsideCover, owned.content(0))
        assertNull(owned.sideBefore(0))
        assertNull(owned.sideAfter(113))
    }

    @Test fun turnsMoveOneSpreadOrOnePage() {
        val owned = BookSequence(spread, lastReadablePage = 113)
        assertEquals(52, owned.next(51))
        assertEquals(49, owned.previous(51))
        assertEquals(1, owned.previous(3))
        assertNull(owned.previous(1))
        assertNull(owned.next(113))
        val trial = BookSequence(single, lastReadablePage = 9)
        assertEquals(10, trial.next(9))
        assertNull(trial.next(10))
        assertEquals(9, trial.previous(10))
        assertNull(trial.previous(1))
    }

    @Test fun trialSpreadEndsWithPaywallFacingPageNine() {
        val trial = BookSequence(spread, lastReadablePage = 9)
        assertEquals(listOf(8, 9), trial.sides(showing = 9))
        assertEquals(listOf(10, 11), trial.sides(showing = 10))
        assertEquals(BookPageContent.InsideCover, trial.content(11))
        assertNull(trial.sideAfter(11))
    }
}
