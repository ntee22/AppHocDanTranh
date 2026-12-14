package vn.hocdantranh.guzheng.data.book

import android.content.Context
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONArray
import org.json.JSONObject
import vn.hocdantranh.guzheng.data.premium.PlaybackError
import vn.hocdantranh.guzheng.data.premium.PlaybackException

/** No connection ([isOffline]) or the page could not be read. */
class BookPageException(val isOffline: Boolean) : Exception(if (isOffline) "offline" else "unavailable")

data class FetchResult(val status: Int, val body: ByteArray)

/** Throws [IOException] when the network is unreachable. */
fun interface PageFetcher {
    suspend fun fetch(url: String): FetchResult
}

/** Plain HTTP with caching off, so pages only ever reach the disk encrypted. */
object HttpPageFetcher : PageFetcher {
    override suspend fun fetch(url: String): FetchResult = withContext(Dispatchers.IO) {
        val connection = URL(url).openConnection()
        connection.useCaches = false
        connection.connectTimeout = 20_000
        connection.readTimeout = 30_000
        if (connection is HttpURLConnection) {
            try {
                val status = connection.responseCode
                val body = if (status < 400) connection.inputStream.use { it.readBytes() } else ByteArray(0)
                FetchResult(status, body)
            } finally {
                connection.disconnect()
            }
        } else {
            FetchResult(200, connection.getInputStream().use { it.readBytes() }) // file: URLs in debug
        }
    }
}

data class BookManifest(val version: Int, val pageCount: Int, val toc: List<TocEntry>, val watermarkId: String)

/**
 * Downloads the pages of a purchased book and keeps them on the device, encrypted, so the book
 * opens without a connection but its files are useless when copied off. Mirrors iOS `BookPageStore`.
 */
class BookPageStore(
    private val book: Book,
    private val service: BookAccessService,
    private val fetcher: PageFetcher,
    private val directory: File,
    private val cipher: PageCipher,
    private val scope: CoroutineScope,
    private val bundledToc: () -> List<TocEntry>,
    private val now: () -> Long = System::currentTimeMillis,
    /** Where pages are read and decrypted: never the UI thread, a page takes a few hundred ms. */
    private val disk: CoroutineDispatcher = Dispatchers.IO,
) {
    private val lock = Mutex()
    private var saved: BookManifest? = null
    private var access: BookAccess? = null
    private var accessExpires = 0L
    private var accessTask: Deferred<BookAccess>? = null
    private val downloads = mutableMapOf<Int, Deferred<ByteArray>>()
    /** Goes up when stored pages are thrown away, so a download already under way is not written back. */
    private var generation = 0

    // region Reading

    /**
     * Checks for a newer edition, and falls back to what is on the device when the server cannot
     * be reached in time. A refusal (refund, too many devices) is always passed on.
     */
    suspend fun manifest(): BookManifest {
        val local = lock.withLock { loadSaved() }
        if (local == null) {
            freshAccess()
            return lock.withLock { saved } ?: throw BookPageException(isOffline = false)
        }
        val refresh = lock.withLock { startAccessLocked() }
        try {
            withTimeoutOrNull(REFRESH_PATIENCE_MS) { refresh.await() }
        } catch (e: PlaybackException) {
            if (e.error != PlaybackError.UNAVAILABLE) throw e
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            // Offline or server trouble: the copy on the device is enough.
        }
        return lock.withLock { saved ?: local }
    }

    suspend fun imageData(page: Int): ByteArray = withContext(disk) {
        val task = lock.withLock {
            stored(page)?.let { return@withContext it }
            downloads[page] ?: scope.async { download(page) }.also { downloads[page] = it }
        }
        try {
            task.await()
        } finally {
            lock.withLock { if (downloads[page] === task) downloads.remove(page) }
        }
    }

    /** The page being read first, then four ahead and two behind. */
    suspend fun prefetch(around: Int) {
        val count = lock.withLock { loadSaved()?.pageCount } ?: book.pageCount
        for (next in listOf(around, around + 1, around + 2, around - 1, around + 3, around + 4, around - 2)) {
            if (next < 1 || next > count) continue
            // Already on the device: nothing to fetch, and decrypting it here would be wasted.
            if (lock.withLock { loadSaved() != null && file(next).exists() }) continue
            try {
                imageData(next)
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                return
            }
        }
    }

    /** Fetches whatever is still missing, three pages at a time; stops at the first failure. */
    suspend fun downloadAll() {
        val missing = lock.withLock {
            val count = loadSaved()?.pageCount ?: return
            (1..count).filter { !file(it).exists() }
        }
        for (batch in missing.chunked(3)) {
            val ok = batch.map { page -> scope.async { runCatching { imageData(page) }.isSuccess } }.awaitAll()
            if (!ok.all { it }) return
        }
    }

    fun hasDownloads(): Boolean = directory.exists()

    suspend fun removeAll() {
        lock.withLock {
            generation++
            accessTask?.cancel()
            downloads.values.forEach { it.cancel() }
            accessTask = null
            downloads.clear()
            access = null
            saved = null
            directory.deleteRecursively()
        }
    }

    // endregion
    // region Network

    private suspend fun download(page: Int): ByteArray {
        var links = currentAccess()
        var startedIn = lock.withLock { generation }
        repeat(2) { attempt ->
            if (page !in 1..links.pageUrls.size) throw BookPageException(isOffline = false)
            val result = fetch(links.pageUrls[page - 1])
            if (result.status == 200 && result.body.isJpeg()) {
                lock.withLock { if (generation == startedIn) runCatching { store(result.body, file(page), label(page)) } }
                return result.body
            }
            if (result.status != 403 || attempt > 0) throw BookPageException(isOffline = false)
            links = freshAccess()
            startedIn = lock.withLock { generation }
        }
        throw BookPageException(isOffline = false)
    }

    private suspend fun fetch(url: String): FetchResult = try {
        fetcher.fetch(url)
    } catch (e: IOException) {
        throw BookPageException(isOffline = true)
    }

    private suspend fun currentAccess(): BookAccess {
        lock.withLock { access?.takeIf { now() < accessExpires }?.let { return it } }
        return freshAccess()
    }

    /** Asks for new links; callers that arrive meanwhile share the same request. */
    private suspend fun freshAccess(): BookAccess = lock.withLock { startAccessLocked() }.await()

    private fun startAccessLocked(): Deferred<BookAccess> {
        accessTask?.takeIf { it.isActive }?.let { return it }
        val startedIn = generation
        val task = scope.async {
            val value = try {
                service.access(book)
            } catch (e: IOException) {
                throw BookPageException(isOffline = true)
            }
            val known = lock.withLock { loadSaved() }
            val toc = known?.toc?.takeIf { known.version == value.version }
                ?: runCatching { BookToc.parse(String(fetch(value.tocUrl).body)) }.getOrNull()?.takeIf { it.isNotEmpty() }
                ?: bundledToc()
            lock.withLock {
                if (generation != startedIn) throw BookPageException(isOffline = false)
                adoptLocked(value, toc)
            }
            value
        }
        accessTask = task
        return task
    }

    private fun adoptLocked(value: BookAccess, toc: List<TocEntry>) {
        val old = loadSaved()
        if (old != null && old.version != value.version) {
            generation++
            downloads.clear()
            directory.deleteRecursively()
        }
        // A minute early, so a link does not run out halfway through a download.
        access = value
        accessExpires = now() + (value.expiresInSeconds - 60) * 1000L
        val manifest = BookManifest(value.version, value.pageCount, toc, value.watermarkId)
        saved = manifest
        runCatching { store(encode(manifest).toByteArray(), manifestFile, "manifest") }
    }

    // endregion
    // region Disk

    private val manifestFile get() = File(directory, "manifest")
    private fun file(page: Int) = File(directory, "v${saved?.version ?: 0}/%03d".format(page))
    private fun label(page: Int) = "v${saved?.version ?: 0}/$page"

    private fun loadSaved(): BookManifest? {
        if (saved == null) open(manifestFile, "manifest")?.let { saved = decode(String(it)) }
        return saved
    }

    private fun stored(page: Int): ByteArray? {
        if (loadSaved() == null) return null
        return open(file(page), label(page))
    }

    private fun store(data: ByteArray, to: File, label: String) {
        to.parentFile?.mkdirs()
        val temp = File(to.parentFile, to.name + ".tmp")
        temp.writeBytes(cipher.seal(data, label))
        if (!temp.renameTo(to)) {
            temp.delete()
            throw IOException("could not save ${to.name}")
        }
    }

    private fun open(file: File, label: String): ByteArray? {
        if (!file.exists()) return null
        return cipher.open(file.readBytes(), label) ?: run {
            file.delete() // damaged: download it again
            null
        }
    }

    private fun ByteArray.isJpeg() = size > 2 && this[0] == 0xFF.toByte() && this[1] == 0xD8.toByte()

    // endregion

    companion object {
        /** How long opening an already downloaded book waits to hear about a newer edition. */
        const val REFRESH_PATIENCE_MS = 3_000L

        private fun encode(m: BookManifest): String = JSONObject()
            .put("version", m.version)
            .put("pageCount", m.pageCount)
            .put("watermarkID", m.watermarkId)
            .put(
                "toc",
                JSONArray(m.toc.map {
                    JSONObject().put("title", it.title).put("page", it.page)
                        .put("level", if (it.level == TocLevel.LESSON) "lesson" else "item")
                }),
            ).toString()

        private fun decode(json: String): BookManifest? = runCatching {
            val o = JSONObject(json)
            BookManifest(o.getInt("version"), o.getInt("pageCount"), BookToc.parse(o.getJSONArray("toc").toString()), o.getString("watermarkID"))
        }.getOrNull()

        private val stores = mutableMapOf<String, BookPageStore>()

        /** One store per book, so the reader and the refund check act on the same files. */
        @Synchronized
        fun shared(context: Context, book: Book): BookPageStore = stores.getOrPut(book.id) {
            val app = context.applicationContext
            BookPageStore(
                book = book,
                service = BookAccessServiceProvider.current(app),
                fetcher = HttpPageFetcher,
                directory = File(app.noBackupFilesDir, "books/${book.id}"),
                cipher = AesGcmPageCipher.keystore(),
                scope = CoroutineScope(SupervisorJob() + Dispatchers.IO),
                bundledToc = { BookToc.bundled(app) },
            )
        }
    }
}
