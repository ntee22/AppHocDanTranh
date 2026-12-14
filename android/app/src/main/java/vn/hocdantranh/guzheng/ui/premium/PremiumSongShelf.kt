package vn.hocdantranh.guzheng.ui.premium

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SmartDisplay
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import vn.hocdantranh.guzheng.FeatureFlags
import vn.hocdantranh.guzheng.data.billing.BillingRepository
import vn.hocdantranh.guzheng.data.premium.isUnlocked
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.premium.PremiumIncludeIcon
import vn.hocdantranh.guzheng.data.premium.PremiumSong
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** The "Premium" row at the top of the Video tab. Mirrors iOS `PremiumSongShelf`. */
@Composable
fun PremiumSongShelf(
    songs: List<PremiumSong>,
    onSongClick: (PremiumSong) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val billing = remember(context) { BillingRepository.get(context) }
    val owned by billing.ownedProducts.collectAsStateWithLifecycle()
    Column(modifier.fillMaxWidth().padding(bottom = 18.dp)) {
        Column(Modifier.padding(horizontal = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            PremiumBadge()
            Text(
                text = stringResource(R.string.premium_shelf_title),
                color = VintageColors.inkDark,
                fontSize = 22.sp,
                fontWeight = FontWeight.Medium,
                fontFamily = FontFamily.Serif,
            )
        }
        Spacer(Modifier.height(10.dp))

        BoxWithConstraints(Modifier.fillMaxWidth()) {
            // With a single song the card spans the row instead of leaving it half empty.
            val cardWidth = if (songs.size == 1) maxWidth else 320.dp
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                contentPadding = PaddingValues(vertical = 4.dp),
            ) {
                items(songs, key = { it.id }) { song ->
                    val isOwned = billing.simulatePurchased || isUnlocked(song, owned, FeatureFlags.IAP_ENABLED)
                    PremiumSongCard(song, isOwned, Modifier.width(cardWidth)) { onSongClick(song) }
                }
            }
        }
    }
}

@Composable
private fun PremiumSongCard(song: PremiumSong, owned: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Row(
        modifier
            .height(223.dp)
            .clip(shape)
            .background(VintageColors.paperWarm)
            .border(1.2.dp, VintageColors.vintageGold.copy(alpha = 0.55f), shape)
            .clickable(onClick = onClick)
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(
            Modifier
                .width(112.dp)
                .fillMaxHeight()
                .clip(RoundedCornerShape(10.dp))
                .background(VintageColors.woodSoft.copy(alpha = 0.4f))
        ) {
            AsyncImage(
                model = song.coverUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
            Row(
                Modifier
                    .align(Alignment.BottomStart)
                    .padding(7.dp)
                    .clip(RoundedCornerShape(50))
                    .background(VintageColors.inkDark.copy(alpha = 0.7f))
                    .padding(horizontal = 7.dp, vertical = 3.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Filled.PlayArrow, null, tint = VintageColors.paper, modifier = Modifier.size(11.dp))
                Text("Trailer", color = VintageColors.paper, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            }
        }

        Column(Modifier.weight(1f).padding(vertical = 6.dp)) {
            Text(
                text = song.title,
                color = VintageColors.inkDark,
                fontSize = 22.sp,
                fontWeight = FontWeight.SemiBold,
                fontFamily = FontFamily.Serif,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Text(song.originalTitle, color = VintageColors.inkMuted, fontSize = 14.sp, fontFamily = FontFamily.Serif)

            Spacer(Modifier.height(8.dp))
            song.includes.forEach { item ->
                Row(
                    Modifier.padding(vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(item.icon.vector, null, tint = VintageColors.inkSoft, modifier = Modifier.size(14.dp))
                    Text(item.title, color = VintageColors.inkSoft, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }

            Spacer(Modifier.weight(1f))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(if (owned) R.string.premium_owned else R.string.premium_view_details),
                    color = VintageColors.woodDark,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                )
                Icon(
                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    null,
                    tint = VintageColors.woodDark,
                    modifier = Modifier.size(16.dp),
                )
            }
        }
    }
}

@Composable
fun PremiumBadge(modifier: Modifier = Modifier) {
    Row(
        modifier
            .clip(RoundedCornerShape(50))
            .background(VintageColors.vintageGold.copy(alpha = 0.25f))
            .padding(horizontal = 8.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(Icons.Filled.WorkspacePremium, null, tint = VintageColors.woodDark, modifier = Modifier.size(12.dp))
        Text(
            "PREMIUM",
            color = VintageColors.woodDark,
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = 1.5.sp,
        )
    }
}

val PremiumIncludeIcon.vector: ImageVector
    get() = when (this) {
        PremiumIncludeIcon.VIDEO -> Icons.Filled.SmartDisplay
        PremiumIncludeIcon.SHEET -> Icons.Filled.LibraryMusic
        PremiumIncludeIcon.BEAT -> Icons.Filled.GraphicEq
    }
