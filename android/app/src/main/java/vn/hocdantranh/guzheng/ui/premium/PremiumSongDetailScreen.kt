package vn.hocdantranh.guzheng.ui.premium

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.LockOpen
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import vn.hocdantranh.guzheng.FeatureFlags
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.premium.PremiumInclude
import vn.hocdantranh.guzheng.data.premium.PremiumSong
import vn.hocdantranh.guzheng.ui.components.BrushDivider
import vn.hocdantranh.guzheng.ui.components.OverlineLabel
import vn.hocdantranh.guzheng.ui.components.PaperBackground
import vn.hocdantranh.guzheng.ui.lessons.YouTubeLessonPlayer
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** Width at which the trailer moves beside the details: an unfolded foldable or a tablet. */
private val TwoPaneMinWidth: Dp = 600.dp

/**
 * Detail for a paid song: free trailer, what's included, and the buy bar.
 * Mirrors iOS `PremiumSongDetailView`; phase 1, so the button reads "coming soon".
 */
@Composable
fun PremiumSongDetailScreen(
    song: PremiumSong,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    isOnSale: Boolean = FeatureFlags.IAP_ENABLED,
    trailer: @Composable (Modifier) -> Unit = { YouTubeLessonPlayer(song.trailerVideoId, it) },
) {
    Box(modifier.fillMaxSize()) {
        PaperBackground()

        Column(Modifier.fillMaxSize()) {
            TopBar(song, onBack)

            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                if (maxWidth >= TwoPaneMinWidth) {
                    // Side by side: a 9:16 trailer would otherwise fill the whole open screen.
                    Row(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 16.dp)) {
                        Box(Modifier.weight(0.42f).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                            // Open foldables are wider than tall: size the 9:16 trailer from
                            // the height, or it overflows over the top bar.
                            Trailer(trailer, Modifier.fillMaxHeight().widthIn(max = 320.dp), fitHeight = true)
                        }
                        Spacer(Modifier.size(24.dp))
                        Column(Modifier.weight(0.58f).verticalScroll(rememberScrollState())) {
                            Details(song, horizontalPadding = 0.dp)
                        }
                    }
                } else {
                    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                        Box(Modifier.fillMaxWidth().padding(top = 16.dp), contentAlignment = Alignment.Center) {
                            Trailer(trailer, Modifier.widthIn(max = 230.dp))
                        }
                        Details(song, horizontalPadding = 24.dp)
                    }
                }
            }

            BuyBar(isOnSale)
        }
    }
}

@Composable
private fun TopBar(song: PremiumSong, onBack: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .background(VintageColors.paper.copy(alpha = 0.95f))
            .padding(horizontal = 4.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack) {
            Icon(
                Icons.AutoMirrored.Filled.ArrowBack,
                contentDescription = stringResource(R.string.lesson_back),
                tint = VintageColors.inkDark,
            )
        }
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            OverlineLabel(text = "Premium · ${song.title}")
        }
        Box(Modifier.size(48.dp))
    }
}

@Composable
private fun Trailer(
    trailer: @Composable (Modifier) -> Unit,
    modifier: Modifier,
    fitHeight: Boolean = false,
) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        val shape = RoundedCornerShape(14.dp)
        val size = if (fitHeight) {
            Modifier.weight(1f, fill = false).aspectRatio(9f / 16f, matchHeightConstraintsFirst = true)
        } else {
            Modifier.fillMaxWidth().aspectRatio(9f / 16f)
        }
        Box(
            size
                .shadow(12.dp, shape)
                .clip(shape)
        ) {
            trailer(Modifier.fillMaxSize())
        }
        Text(
            stringResource(R.string.premium_trailer_caption),
            color = VintageColors.inkMuted,
            fontSize = 12.sp,
            fontStyle = FontStyle.Italic,
            fontFamily = FontFamily.Serif,
            modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun Details(song: PremiumSong, horizontalPadding: Dp) {
    Column(Modifier.padding(horizontal = horizontalPadding).padding(top = 22.dp, bottom = 24.dp)) {
        PremiumBadge()
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(
                song.title,
                color = VintageColors.inkDark,
                fontSize = 30.sp,
                fontWeight = FontWeight.Medium,
                fontFamily = FontFamily.Serif,
            )
            Text(
                song.originalTitle,
                color = VintageColors.inkMuted,
                fontSize = 18.sp,
                fontFamily = FontFamily.Serif,
                modifier = Modifier.padding(bottom = 4.dp),
            )
        }
        Spacer(Modifier.height(8.dp))
        Text(song.description, color = VintageColors.inkSoft, fontSize = 15.sp, lineHeight = 22.sp)

        BrushDivider(Modifier.padding(vertical = 18.dp))

        OverlineLabel(text = stringResource(R.string.premium_includes))
        Spacer(Modifier.height(12.dp))
        val shape = RoundedCornerShape(14.dp)
        Column(
            Modifier
                .fillMaxWidth()
                .clip(shape)
                .background(VintageColors.paperWarm)
                .border(1.dp, VintageColors.vintageGold.copy(alpha = 0.4f), shape)
        ) {
            song.includes.forEachIndexed { index, item ->
                IncludeRow(item)
                if (index < song.includes.lastIndex) {
                    HorizontalDivider(
                        Modifier.padding(start = 58.dp),
                        color = VintageColors.inkMuted.copy(alpha = 0.2f),
                    )
                }
            }
        }
    }
}

@Composable
private fun IncludeRow(item: PremiumInclude) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(
            Modifier.size(30.dp).clip(CircleShape).background(VintageColors.vintageGold.copy(alpha = 0.2f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(item.icon.vector, null, tint = VintageColors.woodDark, modifier = Modifier.size(17.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(item.title, color = VintageColors.inkDark, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(item.detail, color = VintageColors.inkMuted, fontSize = 12.sp)
        }
        Icon(Icons.Filled.Lock, null, tint = VintageColors.inkMuted.copy(alpha = 0.7f), modifier = Modifier.size(14.dp))
    }
}

@Composable
private fun BuyBar(isOnSale: Boolean) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(VintageColors.paperWarm)
            .padding(horizontal = 24.dp)
            .padding(top = 10.dp, bottom = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Row(
            Modifier
                .widthIn(max = 480.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(50))
                .background(if (isOnSale) VintageColors.woodDark else VintageColors.inkMuted)
                // Phase 3: launch Play Billing for song.productId here.
                .padding(vertical = 14.dp),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                if (isOnSale) Icons.Filled.LockOpen else Icons.Filled.Schedule,
                null,
                tint = VintageColors.paper,
                modifier = Modifier.size(18.dp),
            )
            Spacer(Modifier.size(8.dp))
            Text(
                stringResource(if (isOnSale) R.string.premium_unlock else R.string.premium_coming_soon),
                color = VintageColors.paper,
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
            )
        }
        Text(
            stringResource(R.string.premium_buy_once),
            color = VintageColors.inkMuted,
            fontSize = 12.sp,
            modifier = Modifier.padding(top = 6.dp),
        )
    }
}
