package vn.hocdantranh.guzheng.data.book

/**
 * Which pages are on screen: one on a phone, two facing pages on an open fold or a landscape
 * tablet. As in a printed book, odd pages are on the right and page 1 faces the inside cover.
 * Mirrors iOS `BookLayout.swift`.
 */
data class BookLayout(val pageCount: Int, val isSpread: Boolean) {
    /** `null` is a side with no page: the inside of the cover, or past the last page. */
    fun visiblePages(page: Int): List<Int?> {
        val clamped = clamp(page)
        if (!isSpread) return listOf(clamped)
        val left = clamped - clamped % 2
        return listOf(left, left + 1).map { if (it in 1..pageCount) it else null }
    }

    fun clamp(page: Int): Int = page.coerceIn(1, pageCount)
}

sealed interface BookPageContent {
    /** A side with no page: the inside of the cover, or the blank side after the end. */
    data object InsideCover : BookPageContent
    data class Page(val number: Int) : BookPageContent
    data object Paywall : BookPageContent
}

/**
 * The order of the sides of the book. A side has the same number as its page; side 0 is the
 * inside of the cover, and in the trial the side after the last free page is the paywall.
 */
data class BookSequence(val layout: BookLayout, val lastReadablePage: Int) {
    private val isTrial get() = lastReadablePage < layout.pageCount
    /** The last side a turn can reach: the paywall in the trial, else the last page (or the blank side after it). */
    val lastSide: Int
        get() {
            val last = if (isTrial) lastReadablePage + 1 else layout.pageCount
            return if (layout.isSpread && last % 2 == 0) last + 1 else last
        }
    private val firstSide get() = if (layout.isSpread) 0 else 1

    fun content(side: Int): BookPageContent = when {
        side in 1..lastReadablePage -> BookPageContent.Page(side)
        isTrial && side == lastReadablePage + 1 -> BookPageContent.Paywall
        else -> BookPageContent.InsideCover
    }

    fun sideAfter(side: Int): Int? = if (side < lastSide) side + 1 else null
    fun sideBefore(side: Int): Int? = if (side > firstSide) side - 1 else null

    /** The sides on screen when the book is open at [page]; a locked page leads to the paywall. */
    fun sides(showing: Int): List<Int> {
        val side = minOf(layout.clamp(showing), if (isTrial) lastReadablePage + 1 else layout.pageCount)
        if (!layout.isSpread) return listOf(side)
        val left = side - side % 2
        return listOf(left, left + 1)
    }

    /** The page to open one turn forward from [page], or `null` at the end. */
    fun next(page: Int): Int? = sideAfter(sides(page).last())

    /** The page to open one turn back from [page], or `null` at the start. */
    fun previous(page: Int): Int? = sideBefore(sides(page).first())?.coerceAtLeast(1)
}

/**
 * The white margins cut off a scan on a narrow screen, as fractions of its width and height.
 * Measured over all 113 pages and kept below the smallest margin found, so no text is lost.
 * Mirrors iOS `PageMargins`.
 */
object PageMargins {
    const val LEFT = 0.085f
    const val RIGHT = 0.055f
    const val TOP = 0.065f
    const val BOTTOM = 0.035f

    /** One page that would be limited by the screen's width: trimming makes the text larger. */
    fun trims(width: Float, height: Float, isSpread: Boolean, scanAspect: Float): Boolean =
        !isSpread && height / width > scanAspect * 1.05f

    /** Height over width of a trimmed page. */
    fun trimmedAspect(scanAspect: Float): Float = scanAspect * (1 - TOP - BOTTOM) / (1 - LEFT - RIGHT)
}
