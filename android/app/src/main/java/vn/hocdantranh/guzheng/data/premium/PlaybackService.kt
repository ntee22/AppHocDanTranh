package vn.hocdantranh.guzheng.data.premium

import android.annotation.SuppressLint
import android.content.Context
import android.provider.Settings
import androidx.annotation.StringRes
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject
import vn.hocdantranh.guzheng.BuildConfig
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.billing.BillingRepository

enum class PlaybackKind { VIDEO, BEAT }

/** A short-lived signed stream plus the anonymous tag drawn over the picture. */
data class PlaybackGrant(val url: String, val watermarkId: String)

enum class PlaybackError(@StringRes val message: Int) {
    NOT_PURCHASED(R.string.playback_not_purchased),
    TOO_MANY_DEVICES(R.string.playback_too_many_devices),
    UNAVAILABLE(R.string.playback_unavailable),
}

class PlaybackException(val error: PlaybackError) : Exception(error.name)

/** Callable-function error status → what the screen says. */
fun playbackError(status: String): PlaybackError = when (status) {
    "RESOURCE_EXHAUSTED" -> PlaybackError.TOO_MANY_DEVICES
    "PERMISSION_DENIED", "UNAUTHENTICATED" -> PlaybackError.NOT_PURCHASED
    else -> PlaybackError.UNAVAILABLE
}

/**
 * Asks the `getPlaybackToken` Cloud Function for a signed Cloudflare Stream URL. The server
 * checks the purchase token with Google; video and beat IDs never reach the app.
 * Mirrors iOS `RemotePlaybackService`.
 */
object PlaybackService {
    private const val ENDPOINT =
        "https://asia-southeast1-apphocdantranh.cloudfunctions.net/getPlaybackToken"

    /** Public sample stream for debug builds with a simulated purchase: no backend, no cost. */
    private const val SAMPLE =
        "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"

    @SuppressLint("HardwareIds") // Only used to cap one purchase at a few devices.
    suspend fun grant(context: Context, song: PremiumSong, kind: PlaybackKind): PlaybackGrant {
        val billing = BillingRepository.get(context)
        if (BuildConfig.DEBUG && billing.simulatePurchased) {
            delay(300)
            return PlaybackGrant(SAMPLE, "debug000")
        }
        val token = billing.purchaseToken(song.productId)
            ?: throw PlaybackException(PlaybackError.NOT_PURCHASED)
        val deviceId = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID).orEmpty()
        val body = JSONObject().put(
            "data",
            JSONObject()
                .put("platform", "android")
                .put("songId", song.id)
                .put("kind", kind.name.lowercase())
                .put("signedTransaction", token)
                .put("deviceId", deviceId),
        )
        return withContext(Dispatchers.IO) { post(body.toString()) }
    }

    private fun post(body: String): PlaybackGrant = try {
        val connection = URL(ENDPOINT).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 20_000
            connection.readTimeout = 20_000
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use { it.write(body.toByteArray()) }
            val stream = if (connection.responseCode < 400) connection.inputStream else connection.errorStream
            val json = JSONObject(stream.bufferedReader().use { it.readText() })
            val result = json.optJSONObject("result")
                ?: throw PlaybackException(playbackError(json.optJSONObject("error")?.optString("status").orEmpty()))
            PlaybackGrant(result.getString("url"), result.getString("watermarkID"))
        } finally {
            connection.disconnect()
        }
    } catch (e: PlaybackException) {
        throw e
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        throw PlaybackException(PlaybackError.UNAVAILABLE)
    }
}
