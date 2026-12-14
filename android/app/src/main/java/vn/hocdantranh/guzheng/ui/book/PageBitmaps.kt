package vn.hocdantranh.guzheng.ui.book

import android.util.LruCache
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Decoded pages kept for the turn either way. A page asked for twice while it is still loading
 * (the page on screen and the leaf turning onto it) is read and decoded only once.
 */
class PageBitmaps<T : Any>(capacity: Int) {
    private val cache = LruCache<String, T>(capacity)
    private val lock = Mutex()
    private val loading = mutableMapOf<String, CompletableDeferred<T>>()

    fun peek(key: String): T? = cache.get(key)

    suspend fun get(key: String, load: suspend () -> T): T {
        cache.get(key)?.let { return it }
        var mine = false
        val pending = lock.withLock {
            cache.get(key)?.let { return it }
            loading[key] ?: CompletableDeferred<T>().also { loading[key] = it; mine = true }
        }
        if (!mine) {
            return try {
                pending.await()
            } catch (e: CancellationException) {
                // The view loading it went away; load it here instead, unless this one is gone too.
                currentCoroutineContext().ensureActive()
                get(key, load)
            }
        }
        try {
            val value = load()
            cache.put(key, value)
            pending.complete(value)
            return value
        } catch (e: Throwable) {
            pending.completeExceptionally(e)
            throw e
        } finally {
            lock.withLock { loading.remove(key) }
        }
    }
}
