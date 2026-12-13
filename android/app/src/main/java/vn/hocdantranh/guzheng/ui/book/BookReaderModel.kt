package vn.hocdantranh.guzheng.ui.book

import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import vn.hocdantranh.guzheng.data.book.Book
import vn.hocdantranh.guzheng.data.book.BookPageStore
import vn.hocdantranh.guzheng.data.book.BookToc
import vn.hocdantranh.guzheng.data.book.TocEntry

/** Where the reader is in the book, and where each page's picture comes from. Mirrors iOS `BookReaderModel`. */
class BookReaderModel(
    val book: Book,
    private val store: BookPageStore,
    isOwned: Boolean,
    private val prefs: SharedPreferences,
    bundledToc: List<TocEntry>,
) {
    var isOwned by mutableStateOf(isOwned)
        private set
    var pageCount by mutableIntStateOf(book.pageCount)
        private set
    var toc by mutableStateOf(bundledToc)
        private set
    var watermarkId by mutableStateOf<String?>(null)
        private set
    /** Why the purchased book could not be opened yet; the trial pages still can. */
    var accessError by mutableStateOf<Throwable?>(null)
        private set

    /** The page on screen. During the trial, one past the last free page is the paywall. */
    var page by mutableIntStateOf(
        (if (isOwned) prefs.getInt(lastPageKey(book), 1) else 1).coerceIn(1, book.pageCount),
    )
        private set

    /** A page could not be fetched; the next one that can means the connection is back. */
    private var hasFailedPage = false

    /** Set by the screen to restart [resumeDownload] in its own scope, without holding up a page. */
    var onConnectionBack: () -> Unit = {}

    val lastReadablePage: Int get() = if (isOwned) pageCount else book.previewPageCount
    val isOnPaywall: Boolean get() = page > lastReadablePage
    /** The lesson being read; none on the paywall, which the screen titles with the book. */
    val currentTitle: String? get() = if (isOnPaywall) null else BookToc.current(toc, page)?.title

    fun jump(target: Int) {
        page = target.coerceIn(1, if (isOwned) pageCount else lastReadablePage + 1)
        if (isOwned) prefs.edit().putInt(lastPageKey(book), page).apply()
    }

    /**
     * After buying on the paywall, the reader goes on with the page it was hiding. When Play only
     * confirms an old purchase late, it goes back to where the owner had stopped.
     */
    fun unlock() {
        if (isOwned) return
        val saved = prefs.getInt(lastPageKey(book), 0)
        val target = if (isOnPaywall || saved < 1) page else saved
        isOwned = true
        jump(target)
    }

    /** Opens the purchased book and then fetches the rest of it for offline reading. */
    suspend fun openPurchasedBook() {
        if (!isOwned) return
        try {
            val manifest = store.manifest()
            accessError = null
            pageCount = manifest.pageCount
            if (manifest.toc.isNotEmpty()) toc = manifest.toc
            watermarkId = manifest.watermarkId
            if (page > pageCount) jump(pageCount)
            store.prefetch(page)
            store.downloadAll()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            accessError = e
        }
    }

    suspend fun prefetch() {
        if (isOwned && accessError == null) store.prefetch(page)
    }

    /** The download stops at the first page that fails; this picks up what is still missing. */
    suspend fun resumeDownload() {
        if (isOwned && watermarkId != null) store.downloadAll()
    }

    /** Bytes of a bought page; trial pages come from the app's assets instead. */
    suspend fun pageData(page: Int): ByteArray {
        val data = try {
            store.imageData(page)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            hasFailedPage = true
            throw e
        }
        if (hasFailedPage) {
            hasFailedPage = false
            onConnectionBack()
        }
        return data
    }

    companion object {
        fun lastPageKey(book: Book) = "book.${book.id}.lastPage"
        fun pageNumber(text: String): Int? = text.trim().toIntOrNull()
    }
}
