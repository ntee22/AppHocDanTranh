package vn.hocdantranh.guzheng.ui.book

import androidx.annotation.StringRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import vn.hocdantranh.guzheng.BuildConfig
import vn.hocdantranh.guzheng.FeatureFlags
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.billing.BillingRepository
import vn.hocdantranh.guzheng.data.book.Book
import vn.hocdantranh.guzheng.data.book.BookPageException
import vn.hocdantranh.guzheng.data.premium.PlaybackError
import vn.hocdantranh.guzheng.data.premium.PlaybackException
import vn.hocdantranh.guzheng.ui.billing.findActivity
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** Whether Play says this account owns [book]; debug builds can pretend with the simulated purchase. */
@Composable
fun rememberBookOwned(book: Book): Boolean {
    val billing = BillingRepository.get(LocalContext.current)
    val owned by billing.ownedProducts.collectAsState()
    return book.productId in owned || (BuildConfig.DEBUG && billing.simulatePurchased)
}

/** Why a page or the bought book could not be shown. A refusal is always named. */
@StringRes
fun bookMessage(error: Throwable?, opening: Boolean, justBought: Boolean = false): Int = when {
    error is PlaybackException && error.error == PlaybackError.NOT_PURCHASED -> R.string.book_err_not_purchased
    error is PlaybackException && error.error == PlaybackError.TOO_MANY_DEVICES -> R.string.book_err_devices
    opening && justBought -> R.string.book_bought_offline
    error is BookPageException && error.isOffline ->
        if (opening) R.string.book_err_first_offline else R.string.book_err_offline_page
    else -> R.string.book_err_page
}

/** "Mua · 149.000 ₫", opening Google Play's purchase sheet. */
@Composable
fun BookBuyButton(book: Book, onMessage: (Int) -> Unit, modifier: Modifier = Modifier, onStarted: () -> Unit = {}) {
    val context = LocalContext.current
    val billing = BillingRepository.get(context)
    val products by billing.products.collectAsState()
    val price = products[book.productId]?.oneTimePurchaseOfferDetails?.formattedPrice
    Button(
        onClick = {
            val activity = context.findActivity()
            if (activity == null || !billing.launchPurchase(activity, book.productId)) {
                onMessage(R.string.book_buy_unavailable)
            } else {
                onStarted()
            }
        },
        colors = ButtonDefaults.buttonColors(containerColor = VintageColors.plum, contentColor = VintageColors.paperWarm),
        modifier = modifier.heightIn(min = 44.dp),
    ) {
        Text(
            text = price?.let { stringResource(R.string.book_buy, it) } ?: stringResource(R.string.book_buy_loading),
            fontWeight = FontWeight.SemiBold,
            fontSize = 15.sp,
        )
    }
}

/** Asks Play again what this account owns, and says what was found. */
suspend fun restoreBook(billing: BillingRepository, book: Book): Int {
    val owned = billing.restore() ?: return R.string.book_restore_failed
    return if (book.productId in owned) R.string.book_restore_done else R.string.book_restore_none
}

/** The page after the trial: what the book costs and how to buy it. */
@Composable
fun BookPaywallPage(book: Book, onMessage: (Int) -> Unit, modifier: Modifier = Modifier) {
    val billing = BillingRepository.get(LocalContext.current)
    val scope = rememberCoroutineScope()
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(
            Modifier
                .widthIn(max = 420.dp)
                .verticalScroll(rememberScrollState())
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Image(
                painter = painterResource(R.drawable.book_cover),
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .height(150.dp)
                    .shadow(8.dp, RoundedCornerShape(3.dp))
                    .clip(RoundedCornerShape(3.dp)),
            )
            Text(
                stringResource(R.string.book_keep_reading),
                fontFamily = FontFamily.Serif,
                fontSize = 22.sp,
                fontWeight = FontWeight.Medium,
                color = VintageColors.inkDark,
            )
            Text(
                stringResource(R.string.book_paywall_body, book.pageCount),
                fontSize = 15.sp,
                color = VintageColors.inkSoft,
                textAlign = TextAlign.Center,
            )
            if (FeatureFlags.IAP_ENABLED) BookBuyButton(book, onMessage)
            TextButton(onClick = { scope.launch { onMessage(restoreBook(billing, book)) } }) {
                Text(stringResource(R.string.book_restore), color = VintageColors.woodDark, fontSize = 13.sp)
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(stringResource(R.string.book_devices), fontSize = 12.sp, color = VintageColors.inkMuted, textAlign = TextAlign.Center)
                Text(stringResource(R.string.book_android_only), fontSize = 12.sp, color = VintageColors.inkMuted, textAlign = TextAlign.Center)
            }
        }
    }
}
