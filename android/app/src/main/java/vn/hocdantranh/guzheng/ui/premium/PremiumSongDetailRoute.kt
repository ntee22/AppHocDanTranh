package vn.hocdantranh.guzheng.ui.premium

import android.content.Context
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import vn.hocdantranh.guzheng.FeatureFlags
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.billing.BillingRepository
import vn.hocdantranh.guzheng.data.premium.PremiumCatalog
import vn.hocdantranh.guzheng.data.premium.PremiumSong
import vn.hocdantranh.guzheng.data.premium.isUnlocked
import vn.hocdantranh.guzheng.ui.billing.findActivity

/** What Restore tells the buyer; [owned] is null when Play could not be asked. */
fun restoreMessage(context: Context, owned: Set<String>?): String {
    if (owned == null) return context.getString(R.string.premium_restore_failed)
    val titles = PremiumCatalog.songs.filter { it.productId in owned }.map { it.title }
    return if (titles.isEmpty()) {
        context.getString(R.string.premium_restore_none)
    } else {
        context.getString(R.string.premium_restore_done, titles.joinToString())
    }
}

/** Connects [PremiumSongDetailScreen] to Play Billing and the players. */
@Composable
fun PremiumSongDetailRoute(song: PremiumSong, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val billing = remember(context) { BillingRepository.get(context) }
    val ownedProducts by billing.ownedProducts.collectAsStateWithLifecycle()
    val products by billing.products.collectAsStateWithLifecycle()
    val owned = billing.simulatePurchased || isUnlocked(song, ownedProducts, FeatureFlags.IAP_ENABLED)

    var message by remember { mutableStateOf<String?>(null) }
    var celebrate by remember { mutableStateOf(false) }
    // Only a purchase started from this screen gets fireworks, not an already-owned song.
    var buying by remember { mutableStateOf(false) }
    LaunchedEffect(owned) {
        if (owned && buying) {
            celebrate = true
            buying = false
        }
    }
    // Picks up refunds and purchases made elsewhere.
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { billing.start() }

    Box(Modifier.fillMaxSize()) {
        PremiumSongDetailScreen(
            song = song,
            onBack = onBack,
            owned = owned,
            price = products[song.productId]?.oneTimePurchaseOfferDetails?.formattedPrice,
            message = message,
            onBuy = {
                val activity = context.findActivity()
                if (activity != null && billing.launchPurchase(activity, song.productId)) {
                    buying = true
                    message = null
                } else {
                    message = context.getString(R.string.premium_store_unavailable)
                }
            },
            onRestore = { scope.launch { message = restoreMessage(context, billing.restore()) } },
            fullVideo = { PremiumVideo(song, it) },
            beat = { PremiumBeatCard(song, it) },
        )
        if (owned) SecureScreen()
        if (celebrate) UnlockCelebration(onFinished = { celebrate = false })
    }
}
