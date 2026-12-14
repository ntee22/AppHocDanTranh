package vn.hocdantranh.guzheng.data.book

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.util.concurrent.Executors
import javax.crypto.KeyGenerator
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.job
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import vn.hocdantranh.guzheng.data.premium.PlaybackError
import vn.hocdantranh.guzheng.data.premium.PlaybackException

@RunWith(RobolectricTestRunner::class)
class BookPageStoreTest {
    private val book = Book("test", "book_test", "Test", pageCount = 3, previewPageCount = 1)
    private val dir: File = Files.createTempDirectory("book").toFile()
    private val key = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
    private val realCipher = AesGcmPageCipher { key }

    /** Counts decryptions and notes the thread each one ran on. */
    private inner class CountingCipher : PageCipher {
        var opens = 0
        val threads = mutableListOf<String>()
        override fun seal(data: ByteArray, label: String) = realCipher.seal(data, label)
        override fun open(sealed: ByteArray, label: String): ByteArray? {
            opens++
            threads += Thread.currentThread().name
            return realCipher.open(sealed, label)
        }
    }

    private val cipher = CountingCipher()
    private val diskThread = Executors.newSingleThreadExecutor { Thread(it, "book-disk") }.asCoroutineDispatcher()

    private fun jpeg(page: Int, version: Int = 1) = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), page.toByte(), version.toByte())

    /** Links carry the edition and a serial, so a test can expire the first batch. */
    private inner class FakeService : BookAccessService {
        var version = 1
        var calls = 0
        var refusal: PlaybackError? = null
        var offline = false
        var gate: CompletableDeferred<Unit>? = null

        override suspend fun access(book: Book): BookAccess {
            gate?.await()
            if (offline) throw IOException("offline")
            refusal?.let { throw PlaybackException(it) }
            calls++
            return BookAccess(
                version = version,
                pageCount = 3,
                pageUrls = (1..3).map { "v$version/$it?s=$calls" },
                tocUrl = "v$version/toc?s=$calls",
                watermarkId = "abcd1234",
                expiresInSeconds = 3600,
            )
        }
    }

    private inner class FakeFetcher : PageFetcher {
        var offline = false
        var expiredSerial: Int? = null
        val requests = mutableListOf<String>()

        override suspend fun fetch(url: String): FetchResult {
            if (offline) throw IOException("offline")
            requests += url
            val serial = url.substringAfter("s=").toInt()
            if (serial == expiredSerial) return FetchResult(403, ByteArray(0))
            val version = url.substringAfter("v").substringBefore("/").toInt()
            val name = url.substringAfter("/").substringBefore("?")
            if (name == "toc") return FetchResult(200, """[{"title":"Một","page":1,"level":"item"}]""".toByteArray())
            return FetchResult(200, jpeg(name.toInt(), version))
        }
    }

    private val service = FakeService()
    private val fetcher = FakeFetcher()

    private fun kotlinx.coroutines.test.TestScope.store() = BookPageStore(
        book = book, service = service, fetcher = fetcher, directory = dir, cipher = cipher, disk = diskThread,
        // As in the app: one failed download must not cancel the others.
        scope = CoroutineScope(backgroundScope.coroutineContext + SupervisorJob(backgroundScope.coroutineContext.job)),
        bundledToc = { emptyList() },
    )

    @Test fun pagesAreStoredEncryptedAndReadBackOffline() = runTest {
        val store = store()
        assertArrayEquals(jpeg(2), store.imageData(2))
        val files = dir.walk().filter { it.isFile && it.name != "manifest" }.toList()
        assertEquals(1, files.size)
        assertFalse(files[0].readBytes().contentEquals(jpeg(2)))

        fetcher.offline = true
        service.offline = true
        val reopened = store()
        assertArrayEquals(jpeg(2), reopened.imageData(2))
        assertEquals("abcd1234", reopened.manifest().watermarkId)
    }

    @Test fun readingAPageDecryptsItOffTheCallersThread() = runTest {
        store().imageData(2)
        cipher.threads.clear()
        val reopened = store()
        assertArrayEquals(jpeg(2), reopened.imageData(2))
        assertTrue(cipher.threads.isNotEmpty())
        assertTrue("decrypted on ${cipher.threads}", cipher.threads.all { it == "book-disk" })
    }

    @Test fun prefetchLeavesPagesAlreadyOnTheDeviceAlone() = runTest {
        val store = store()
        store.manifest()
        store.downloadAll()
        assertEquals(3, dir.walk().count { it.isFile && it.name != "manifest" })
        cipher.opens = 0
        store.prefetch(2)
        assertEquals(0, cipher.opens)
    }

    @Test fun expiredLinksAreRenewedOnce() = runTest {
        val store = store()
        store.manifest()
        fetcher.expiredSerial = 1
        assertArrayEquals(jpeg(3), store.imageData(3))
        assertEquals(2, service.calls)
    }

    @Test fun refusalPassesThroughEvenWithASavedCopy() = runTest {
        store().imageData(1)
        service.refusal = PlaybackError.NOT_PURCHASED
        try {
            store().manifest()
            fail("expected a refusal")
        } catch (e: PlaybackException) {
            assertEquals(PlaybackError.NOT_PURCHASED, e.error)
        }
    }

    @Test fun slowServerFallsBackToTheSavedCopy() = runTest {
        store().imageData(1)
        service.gate = CompletableDeferred()
        val manifest = store().manifest()
        assertEquals(1, manifest.version)
        assertEquals("Một", manifest.toc.single().title)
    }

    @Test fun firstOpenOfflineSaysOffline() = runTest {
        service.offline = true
        try {
            store().manifest()
            fail("expected offline")
        } catch (e: BookPageException) {
            assertTrue(e.isOffline)
        }
    }

    @Test fun newEditionReplacesOldPages() = runTest {
        store().imageData(1)
        service.version = 2
        val store = store()
        assertEquals(2, store.manifest().version)
        assertArrayEquals(jpeg(1, version = 2), store.imageData(1))
        assertFalse(dir.walk().any { it.path.contains("/v1/") })
    }

    @Test fun damagedFileIsDownloadedAgain() = runTest {
        store().imageData(2)
        dir.walk().first { it.isFile && it.name == "002" }.writeBytes(byteArrayOf(1, 2, 3))
        val before = fetcher.requests.size
        assertArrayEquals(jpeg(2), store().imageData(2))
        assertTrue(fetcher.requests.size > before)
    }

    @Test fun downloadAllFetchesEveryPageAndRemoveAllDeletesThem() = runTest {
        val store = store()
        store.manifest()
        store.downloadAll()
        assertEquals(3, dir.walk().count { it.isFile && it.name.matches(Regex("\\d{3}")) })
        assertTrue(store.hasDownloads())
        store.removeAll()
        assertFalse(dir.exists())
        assertFalse(store.hasDownloads())
    }
}
