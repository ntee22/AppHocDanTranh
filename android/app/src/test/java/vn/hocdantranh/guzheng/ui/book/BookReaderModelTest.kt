package vn.hocdantranh.guzheng.ui.book

import vn.hocdantranh.guzheng.data.book.TocLevel
import vn.hocdantranh.guzheng.data.book.TocEntry
import android.content.Context
import android.content.SharedPreferences
import androidx.test.core.app.ApplicationProvider
import java.io.IOException
import java.nio.file.Files
import javax.crypto.KeyGenerator
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.job
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import vn.hocdantranh.guzheng.data.billing.BillingProducts
import vn.hocdantranh.guzheng.data.book.AesGcmPageCipher
import vn.hocdantranh.guzheng.data.book.Book
import vn.hocdantranh.guzheng.data.book.BookAccess
import vn.hocdantranh.guzheng.data.book.BookAccessService
import vn.hocdantranh.guzheng.data.book.BookPageStore
import vn.hocdantranh.guzheng.data.book.FetchResult
import vn.hocdantranh.guzheng.data.premium.PlaybackError
import vn.hocdantranh.guzheng.data.premium.PlaybackException

@RunWith(RobolectricTestRunner::class)
class BookReaderModelTest {
    private val book = Book.CO_TRANH
    private lateinit var prefs: SharedPreferences

    @Before fun setUp() {
        prefs = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("book-test", Context.MODE_PRIVATE)
        prefs.edit().clear().commit()
    }

    private var refusal: PlaybackError? = null
    private var offline = false

    private fun TestScope.store() = BookPageStore(
        book = book,
        service = object : BookAccessService {
            override suspend fun access(book: Book): BookAccess {
                if (offline) throw IOException()
                refusal?.let { throw PlaybackException(it) }
                return BookAccess(1, 113, (1..113).map { "p/$it" }, "toc", "abcd1234", 3600)
            }
        },
        fetcher = { url -> FetchResult(200, if (url == "toc") "[]".toByteArray() else byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 1)) },
        directory = Files.createTempDirectory("reader").toFile(),
        cipher = AesGcmPageCipher(KeyGenerator.getInstance("AES").apply { init(256) }.generateKey().let { k -> { k } }),
        scope = CoroutineScope(backgroundScope.coroutineContext + SupervisorJob(backgroundScope.coroutineContext.job)),
        bundledToc = { emptyList() },
    )

    private fun TestScope.model(owned: Boolean) = BookReaderModel(book, store(), owned, prefs, bundledToc = emptyList())

    @Test fun productIsSoldOnPlay() {
        assertTrue(BillingProducts.BOOK_CO_TRANH in BillingProducts.ALL)
        assertEquals(book.productId, BillingProducts.BOOK_CO_TRANH)
    }

    @Test fun trialStartsAtPageOneAndStopsAtThePaywall() = runTest {
        prefs.edit().putInt(BookReaderModel.lastPageKey(book), 50).commit()
        val model = model(owned = false)
        assertEquals(1, model.page)
        model.jump(80)
        assertEquals(10, model.page)
        assertTrue(model.isOnPaywall)
    }

    @Test fun ownerResumesAtTheSavedPage() = runTest {
        prefs.edit().putInt(BookReaderModel.lastPageKey(book), 51).commit()
        val model = model(owned = true)
        assertEquals(51, model.page)
        model.jump(60)
        assertEquals(60, prefs.getInt(BookReaderModel.lastPageKey(book), 0))
        model.jump(500)
        assertEquals(113, model.page)
    }

    @Test fun thePaywallIsNotTitledWithTheLessonItHides() = runTest {
        val toc = listOf(TocEntry("Lời nói đầu", 1, TocLevel.ITEM), TocEntry("(1) Hoa", 10, TocLevel.ITEM))
        val model = BookReaderModel(book, store(), isOwned = false, prefs = prefs, bundledToc = toc)
        model.jump(3)
        assertEquals("Lời nói đầu", model.currentTitle)
        model.jump(10)
        assertNull(model.currentTitle)
    }

    @Test fun buyingOnThePaywallShowsThePageItHid() = runTest {
        prefs.edit().putInt(BookReaderModel.lastPageKey(book), 51).commit()
        val model = model(owned = false)
        model.jump(10)
        model.unlock()
        assertEquals(10, model.page)
        assertFalse(model.isOnPaywall)
    }

    @Test fun lateConfirmationReturnsToTheSavedPage() = runTest {
        prefs.edit().putInt(BookReaderModel.lastPageKey(book), 51).commit()
        val model = model(owned = false)
        model.jump(3)
        model.unlock()
        assertEquals(51, model.page)
    }

    @Test fun pageNumberIgnoresSpaces() {
        assertEquals(12, BookReaderModel.pageNumber(" 12 "))
        assertNull(BookReaderModel.pageNumber("abc"))
    }

    @Test fun openingTheBoughtBookLoadsTheTag() = runTest {
        val model = model(owned = true)
        model.openPurchasedBook()
        assertEquals("abcd1234", model.watermarkId)
        assertNull(model.accessError)
    }

    @Test fun refusalIsKeptForTheScreen() = runTest {
        refusal = PlaybackError.TOO_MANY_DEVICES
        val model = model(owned = true)
        model.openPurchasedBook()
        assertEquals(PlaybackError.TOO_MANY_DEVICES, (model.accessError as PlaybackException).error)
        assertNull(model.watermarkId)
    }
}
