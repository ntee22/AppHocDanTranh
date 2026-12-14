package vn.hocdantranh.guzheng.data.book

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.provider.Settings
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import vn.hocdantranh.guzheng.BuildConfig
import vn.hocdantranh.guzheng.data.billing.BillingRepository
import vn.hocdantranh.guzheng.data.premium.PlaybackError
import vn.hocdantranh.guzheng.data.premium.PlaybackException
import vn.hocdantranh.guzheng.data.premium.playbackError

/** What the server hands out for a purchased book: short-lived links to every page. */
data class BookAccess(
    val version: Int,
    val pageCount: Int,
    val pageUrls: List<String>,
    val tocUrl: String,
    /** Anonymous, per-purchase tag drawn over paid pages so a leak can be traced. */
    val watermarkId: String,
    val expiresInSeconds: Int,
)

/** Throws [PlaybackException] when refused, [IOException] when the server cannot be reached. */
interface BookAccessService {
    suspend fun access(book: Book): BookAccess
}

/** Asks the `getBookAccess` Cloud Function; the server checks the Play purchase token. */
class RemoteBookAccessService(private val context: Context) : BookAccessService {
    @SuppressLint("HardwareIds") // Only used to cap one purchase at a few devices.
    override suspend fun access(book: Book): BookAccess {
        val token = BillingRepository.get(context).purchaseToken(book.productId)
            ?: throw PlaybackException(PlaybackError.NOT_PURCHASED)
        val deviceId = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID).orEmpty()
        val body = JSONObject().put(
            "data",
            JSONObject()
                .put("platform", "android")
                .put("bookId", book.id)
                .put("signedTransaction", token)
                .put("deviceId", deviceId),
        )
        return withContext(Dispatchers.IO) { post(body.toString()) }
    }

    private fun post(body: String): BookAccess {
        val connection = URL(ENDPOINT).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 20_000
            connection.readTimeout = 20_000
            connection.useCaches = false
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use { it.write(body.toByteArray()) }
            val stream = if (connection.responseCode < 400) connection.inputStream else connection.errorStream
            val json = JSONObject(stream.bufferedReader().use { it.readText() })
            val result = json.optJSONObject("result")
                ?: throw PlaybackException(playbackError(json.optJSONObject("error")?.optString("status").orEmpty()))
            val pages = result.getJSONArray("pageURLs")
            return BookAccess(
                version = result.getInt("version"),
                pageCount = result.getInt("pageCount"),
                pageUrls = List(pages.length()) { pages.getString(it) },
                tocUrl = result.getString("tocURL"),
                watermarkId = result.getString("watermarkID"),
                expiresInSeconds = result.getInt("expiresInSeconds"),
            )
        } catch (e: org.json.JSONException) {
            throw PlaybackException(PlaybackError.UNAVAILABLE)
        } finally {
            connection.disconnect()
        }
    }

    private companion object {
        const val ENDPOINT = "https://asia-southeast1-apphocdantranh.cloudfunctions.net/getBookAccess"
    }
}

/**
 * Debug builds with a simulated purchase: numbered stand-in pages, because the real ones are not
 * in this (public) repository. To read the real scans, `adb push` them to the app's
 * `files/book-pages/001.jpg …`.
 */
class MockBookAccessService(private val context: Context) : BookAccessService {
    override suspend fun access(book: Book): BookAccess = withContext(Dispatchers.IO) {
        val copied = File(context.filesDir, "book-pages")
        val folder = if (File(copied, "001.jpg").exists()) copied else File(context.cacheDir, "mock-${book.id}").also { dir ->
            dir.mkdirs()
            for (page in 1..book.pageCount) draw(page, File(dir, name(page)))
        }
        BookAccess(
            version = 1,
            pageCount = book.pageCount,
            pageUrls = (1..book.pageCount).map { File(folder, name(it)).toURI().toString() },
            tocUrl = File(folder, "toc.json").toURI().toString(),
            watermarkId = "00c0ffee",
            expiresInSeconds = 3600,
        )
    }

    private fun name(page: Int) = "%03d.jpg".format(page)

    private fun draw(page: Int, file: File) {
        if (file.exists()) return
        val bitmap = Bitmap.createBitmap(850, 1202, Bitmap.Config.RGB_565)
        Canvas(bitmap).apply {
            drawColor(Color.WHITE)
            drawText("$page", 90f, 300f, Paint().apply { color = Color.DKGRAY; textSize = 220f; isAntiAlias = true })
        }
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 70, it) }
        bitmap.recycle()
    }
}

object BookAccessServiceProvider {
    /** Same rule as premium playback: debug builds with a simulated purchase use the mock. */
    fun current(context: Context): BookAccessService =
        if (BuildConfig.DEBUG && BillingRepository.get(context).simulatePurchased) {
            MockBookAccessService(context.applicationContext)
        } else {
            RemoteBookAccessService(context.applicationContext)
        }
}
