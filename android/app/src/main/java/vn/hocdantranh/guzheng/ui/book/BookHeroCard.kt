package vn.hocdantranh.guzheng.ui.book

import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.window.PopupProperties
import androidx.compose.ui.window.Popup
import vn.hocdantranh.guzheng.ui.premium.UnlockCelebration
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import vn.hocdantranh.guzheng.FeatureFlags
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.book.Book
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** The book at the top of the Sheet tab: read, try or buy it. */
@Composable
fun BookHeroCard(book: Book, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val isOwned = rememberBookOwned(book)
    var lastPage by remember { mutableStateOf(bookPrefs(context).getInt(BookReaderModel.lastPageKey(book), 0)) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        lastPage = bookPrefs(context).getInt(BookReaderModel.lastPageKey(book), 0)
    }
    var message by remember { mutableStateOf<Int?>(null) }
    // Only a purchase started from this card gets fireworks, not a book already owned.
    var buying by remember { mutableStateOf(false) }
    var celebrate by remember { mutableStateOf(false) }
    LaunchedEffect(isOwned) {
        if (isOwned && buying) celebrate = true
        buying = false
    }
    val readTitle = when {
        !isOwned -> stringResource(R.string.book_read_sample)
        lastPage > 1 -> stringResource(R.string.book_continue, lastPage)
        else -> stringResource(R.string.book_read)
    }

    Row(
        modifier
            .fillMaxWidth()
            .padding(bottom = 6.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Brush.linearGradient(listOf(VintageColors.paperWarm, VintageColors.paperDeep)))
            .border(1.dp, VintageColors.vintageGold.copy(alpha = 0.4f), RoundedCornerShape(16.dp))
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .size(width = 140.dp, height = 190.dp)
                .clickable(onClick = onOpen)
                .semantics { contentDescription = "$readTitle, ${book.title}" },
            contentAlignment = Alignment.Center,
        ) {
            // The book's shadow on the table.
            Box(
                Modifier
                    .offset(x = 6.dp, y = 78.dp)
                    .size(width = 96.dp, height = 16.dp)
                    .blur(10.dp)
                    .background(Color(0xFF2A1C0A).copy(alpha = 0.38f), RoundedCornerShape(50)),
            )
            TiltedBook(
                Modifier
                    .size(width = 104.dp, height = 148.dp)
                    .onGloballyPositioned { BookOpening.startBounds = it.boundsInWindow() },
            )
        }

        Column(
            Modifier
                .weight(1f)
                .padding(end = 14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(book.title, fontFamily = FontFamily.Serif, fontWeight = FontWeight.Medium, fontSize = 20.sp, color = VintageColors.inkDark)
            Text(stringResource(R.string.book_pages_by, book.pageCount), fontSize = 13.sp, color = VintageColors.inkSoft)
            if (!isOwned && FeatureFlags.IAP_ENABLED) BookBuyButton(book, onMessage = { message = it }, onStarted = { buying = true })
            if (isOwned) {
                androidx.compose.material3.Button(
                    onClick = onOpen,
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF5C6C50), contentColor = VintageColors.paper),
                    modifier = Modifier.heightIn(min = 44.dp),
                ) { Text(readTitle, fontWeight = FontWeight.SemiBold, fontSize = 15.sp) }
            } else {
                OutlinedButton(
                    onClick = onOpen,
                    border = BorderStroke(1.dp, VintageColors.sageDark.copy(alpha = 0.5f)),
                    modifier = Modifier.heightIn(min = 44.dp),
                ) { Text(readTitle, color = Color(0xFF45533B), fontWeight = FontWeight.SemiBold, fontSize = 15.sp) }
            }
        }
    }

    if (celebrate) {
        // Over the whole screen, not just the card.
        Popup(properties = PopupProperties(focusable = false)) {
            UnlockCelebration(onFinished = { celebrate = false }, body = stringResource(R.string.book_unlocked_body))
        }
    }

    message?.let { text ->
        AlertDialog(
            onDismissRequest = { message = null },
            confirmButton = { TextButton(onClick = { message = null }) { Text("OK", color = VintageColors.woodDark) } },
            text = { Text(stringResource(text), color = VintageColors.inkDark) },
            containerColor = VintageColors.paperWarm,
        )
    }
}

/** The cover turned a little, with the block of pages showing on its edge. */
@Composable
private fun TiltedBook(modifier: Modifier) {
    val density = LocalDensity.current.density
    Box(
        modifier.graphicsLayer {
            rotationZ = -5f
            rotationY = -16f
            cameraDistance = 10f * density
        },
    ) {
        // Page block, peeking out on the open side.
        Box(
            Modifier
                .fillMaxSize()
                .offset(x = 5.dp, y = 2.dp)
                .clip(RoundedCornerShape(topEnd = 3.dp, bottomEnd = 3.dp))
                .background(
                    Brush.horizontalGradient(
                        listOf(Color(0xFFE9DFC9), Color(0xFFFBF6EA), Color(0xFFE2D6BC), Color(0xFFF8F1E1)),
                    ),
                ),
        )
        Image(
            painter = painterResource(R.drawable.book_cover),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .fillMaxSize()
                .shadow(6.dp, RoundedCornerShape(topEnd = 3.dp, bottomEnd = 3.dp))
                .clip(RoundedCornerShape(topEnd = 3.dp, bottomEnd = 3.dp)),
        )
        // Light along the spine.
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.horizontalGradient(
                        0f to Color.Black.copy(alpha = 0.25f),
                        0.06f to Color.White.copy(alpha = 0.12f),
                        0.12f to Color.Transparent,
                    ),
                ),
        )
    }
}
