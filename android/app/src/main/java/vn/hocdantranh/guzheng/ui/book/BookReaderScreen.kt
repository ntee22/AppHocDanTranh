package vn.hocdantranh.guzheng.ui.book

import androidx.compose.ui.draw.alpha
import vn.hocdantranh.guzheng.ui.premium.UnlockCelebration
import vn.hocdantranh.guzheng.data.book.PageMargins
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.CompositionLocalProvider
import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.graphics.Typeface
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import kotlin.math.roundToInt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.book.Book
import vn.hocdantranh.guzheng.data.book.BookLayout
import vn.hocdantranh.guzheng.data.book.BookPageContent
import vn.hocdantranh.guzheng.data.book.BookPageStore
import vn.hocdantranh.guzheng.data.book.BookSequence
import vn.hocdantranh.guzheng.data.book.BookToc
import vn.hocdantranh.guzheng.data.book.TocLevel
import vn.hocdantranh.guzheng.ui.premium.SecureScreen
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** Height over width of a scanned page. */
private const val PAGE_ASPECT = 1202f / 850f

/** Whether pages are drawn without their white margins, on a narrow screen. */
private val LocalTrimsMargins = compositionLocalOf { false }

fun bookPrefs(context: Context) = context.getSharedPreferences("book_reader", Context.MODE_PRIVATE)

/**
 * The book, full screen: trial pages for everyone, then the paywall; every page once bought.
 * The window is secure while it is open, so screenshots and recordings come out black.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookReaderScreen(book: Book, onClose: () -> Unit) {
    SecureScreen()
    BackHandler(onBack = onClose)
    val context = LocalContext.current
    val isOwned = rememberBookOwned(book)
    val scope = rememberCoroutineScope()
    val model = remember {
        BookReaderModel(
            book = book,
            store = BookPageStore.shared(context, book),
            isOwned = isOwned,
            prefs = bookPrefs(context),
            bundledToc = BookToc.bundled(context),
        )
    }
    model.onConnectionBack = { scope.launch { model.resumeDownload() } }
    val cache = remember { PageBitmaps<ImageBitmap>(capacity = 10) }
    var justBought by remember { mutableStateOf(false) }
    var celebrate by remember { mutableStateOf(false) }
    // Opened from the card: the book flies in first, and the reader stays hidden until it lands.
    val openingFrom = remember { BookOpening.take() }
    var isOpening by remember { mutableStateOf(openingFrom != null) }
    var hidesReader by remember { mutableStateOf(openingFrom != null) }
    var openAttempt by remember { mutableIntStateOf(0) }
    var showsBars by remember { mutableStateOf(true) }
    var showsToc by remember { mutableStateOf(false) }
    var showsPageDialog by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<Int?>(null) }

    LaunchedEffect(isOwned, openAttempt) {
        if (!isOwned) return@LaunchedEffect
        if (!model.isOwned) {
            justBought = true
            // Bought from the paywall: celebrate. An old purchase confirmed late is not news.
            if (model.isOnPaywall) celebrate = true
            model.unlock()
        }
        model.openPurchasedBook()
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { scope.launch { model.resumeDownload() } }

    Box(
        Modifier
            .fillMaxSize()
            .alpha(if (hidesReader) 0f else 1f)
            .background(VintageColors.paperDeep),
    ) {
        BoxWithConstraints(
            Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(horizontal = 8.dp, vertical = 12.dp),
            contentAlignment = Alignment.Center,
        ) {
            val isSpread = maxWidth >= 600.dp && maxWidth > maxHeight
            val sequence = BookSequence(BookLayout(model.pageCount, isSpread), model.lastReadablePage)
            // Ready the pages a turn either way would show, so a page never lifts off a blank one.
            LaunchedEffect(sequence, model.page, model.isOwned, model.watermarkId) {
                model.prefetch()
                if (model.isOwned && model.watermarkId == null) return@LaunchedEffect
                val around = listOfNotNull(sequence.next(model.page), sequence.previous(model.page))
                    .flatMap { sequence.sides(it) }
                    .mapNotNull { (sequence.content(it) as? BookPageContent.Page)?.number }
                for (number in around) {
                    try {
                        loadPage(context, model, number, cache)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (_: Exception) {
                        // The page shows its own error when it comes into view.
                    }
                }
            }
            val pagesAcross = if (isSpread) 2 else 1
            val trims = PageMargins.trims(maxWidth.value, maxHeight.value, isSpread, PAGE_ASPECT)
            val aspect = if (trims) PageMargins.trimmedAspect(PAGE_ASPECT) else PAGE_ASPECT
            val width = min(maxWidth, maxHeight / aspect * pagesAcross)
            CompositionLocalProvider(LocalTrimsMargins provides trims) { PageFlipper(
                sequence = sequence,
                page = model.page,
                onPageChange = model::jump,
                onTap = { showsBars = !showsBars },
                side = { side ->
                    BookSide(
                        content = sequence.content(side),
                        model = model,
                        cache = cache,
                        onMessage = { message = it },
                    )
                },
                modifier = Modifier
                    .width(width)
                    .height(width * aspect / pagesAcross),
            ) }
        }

        val error = model.accessError
        if (model.isOwned && error != null) {
            ErrorCard(
                text = stringResource(bookMessage(error, opening = true, justBought = justBought)),
                onRetry = { openAttempt++ },
                modifier = Modifier.align(Alignment.Center),
            )
        }

        AnimatedVisibility(showsBars, enter = fadeIn(), exit = fadeOut(), modifier = Modifier.align(Alignment.TopCenter)) {
            TopBar(
                title = model.currentTitle ?: book.title,
                onClose = onClose,
                onContents = { showsToc = true },
            )
        }
        AnimatedVisibility(showsBars, enter = fadeIn(), exit = fadeOut(), modifier = Modifier.align(Alignment.BottomCenter)) {
            BottomBar(
                page = model.page,
                pageCount = model.pageCount,
                lastPage = if (model.isOwned) model.pageCount else model.lastReadablePage + 1,
                onPage = model::jump,
                onPageLabel = { showsPageDialog = true },
            )
        }
    }

    if (showsToc) {
        ModalBottomSheet(
            onDismissRequest = { showsToc = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = VintageColors.paperWarm,
        ) {
            Text(
                stringResource(R.string.book_contents),
                fontFamily = FontFamily.Serif,
                fontSize = 20.sp,
                color = VintageColors.inkDark,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
            )
            LazyColumn(Modifier.fillMaxWidth()) {
                items(model.toc, key = { "${it.page}-${it.title}" }) { entry ->
                    val locked = entry.page > model.lastReadablePage
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clickable {
                                model.jump(entry.page)
                                showsToc = false
                            }
                            .padding(horizontal = 20.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            entry.title,
                            modifier = Modifier
                                .weight(1f)
                                .padding(start = if (entry.level == TocLevel.LESSON) 0.dp else 14.dp),
                            fontWeight = if (entry.level == TocLevel.LESSON) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (locked) VintageColors.inkMuted else VintageColors.inkDark,
                            fontSize = 15.sp,
                        )
                        if (locked) {
                            Icon(
                                Icons.Filled.Lock,
                                contentDescription = stringResource(R.string.book_locked),
                                tint = VintageColors.inkMuted,
                                modifier = Modifier.size(14.dp).padding(end = 2.dp),
                            )
                        }
                        Text("${entry.page}", color = VintageColors.inkMuted, fontSize = 14.sp, modifier = Modifier.padding(start = 8.dp))
                    }
                }
            }
            Spacer(Modifier.navigationBarsPadding().height(16.dp))
        }
    }

    if (celebrate) UnlockCelebration(onFinished = { celebrate = false }, body = stringResource(R.string.book_unlocked_body))

    if (isOpening && openingFrom != null) {
        BookOpeningOverlay(
            start = openingFrom,
            onReveal = { hidesReader = false },
            onFinished = { isOpening = false },
        )
    }

    if (showsPageDialog) {
        PageDialog(
            pageCount = model.pageCount,
            onGo = {
                model.jump(it)
                showsPageDialog = false
            },
            onDismiss = { showsPageDialog = false },
        )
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

/** One side of the open book: a page, the paywall, or the plain inside of the cover. */
@Composable
private fun BookSide(
    content: BookPageContent,
    model: BookReaderModel,
    cache: PageBitmaps<ImageBitmap>,
    onMessage: (Int) -> Unit,
) {
    when (content) {
        BookPageContent.InsideCover -> Box(Modifier.fillMaxSize().background(VintageColors.paper))
        BookPageContent.Paywall -> BookPaywallPage(
            book = model.book,
            onMessage = onMessage,
            modifier = Modifier.background(VintageColors.paperWarm),
        )
        is BookPageContent.Page -> PageImage(content.number, model, cache)
    }
}

@Composable
private fun PageImage(page: Int, model: BookReaderModel, cache: PageBitmaps<ImageBitmap>) {
    val context = LocalContext.current
    val owned = model.isOwned
    // A bought book waits for the buyer's tag, so no paid page is ever shown without it.
    val ready = !owned || model.watermarkId != null
    var attempt by remember { mutableIntStateOf(0) }
    val key = pageKey(owned, page)
    val result by produceState<Result<ImageBitmap>?>(cache.peek(key)?.let { Result.success(it) }, key, ready, attempt) {
        // The slot is reused when the page changes, so never keep the previous page's image.
        val cached = cache.peek(key)
        if (cached != null) {
            value = Result.success(cached)
            return@produceState
        }
        value = null
        if (!ready) return@produceState
        value = try {
            Result.success(loadPage(context, model, page, cache))
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    Box(Modifier.fillMaxSize().background(Color.White), contentAlignment = Alignment.Center) {
        val bitmap = result?.getOrNull()
        when {
            bitmap != null -> {
                val trims = LocalTrimsMargins.current
                val painter = remember(bitmap, trims) {
                    if (!trims) {
                        BitmapPainter(bitmap)
                    } else {
                        val left = (bitmap.width * PageMargins.LEFT).toInt()
                        val top = (bitmap.height * PageMargins.TOP).toInt()
                        BitmapPainter(
                            bitmap,
                            srcOffset = IntOffset(left, top),
                            srcSize = IntSize(
                                bitmap.width - left - (bitmap.width * PageMargins.RIGHT).toInt(),
                                bitmap.height - top - (bitmap.height * PageMargins.BOTTOM).toInt(),
                            ),
                        )
                    }
                }
                Image(
                    painter = painter,
                    contentDescription = stringResource(R.string.book_page, page),
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.fillMaxSize(),
                )
                model.watermarkId?.takeIf { owned }?.let { Watermark(it) }
            }
            result?.isFailure == true -> ErrorCard(
                text = stringResource(bookMessage(result?.exceptionOrNull(), opening = false)),
                onRetry = { attempt++ },
            )
            model.accessError == null -> CircularProgressIndicator(color = VintageColors.woodDark, strokeWidth = 2.dp, modifier = Modifier.size(28.dp))
        }
    }
}

private fun pageKey(owned: Boolean, page: Int) = "${if (owned) "own" else "trial"}-$page"

/** Reads and decodes [page], a trial page from the app or a bought one from the store, and keeps it in [cache]. */
private suspend fun loadPage(
    context: Context,
    model: BookReaderModel,
    page: Int,
    cache: PageBitmaps<ImageBitmap>,
): ImageBitmap {
    val key = pageKey(model.isOwned, page)
    return cache.get(key) { readAndDecode(context, model, page) }
}

private suspend fun readAndDecode(context: Context, model: BookReaderModel, page: Int): ImageBitmap {
    val bytes = if (model.isOwned) {
        model.pageData(page)
    } else {
        withContext(Dispatchers.IO) {
            context.assets.open(model.book.previewAsset(page)!!).use { it.readBytes() }
        }
    }
    val bitmap = withContext(Dispatchers.Default) {
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
    } ?: error("not an image")
    return bitmap
}

/** The purchase tag, faint and repeated across the page, so a leaked copy can be traced. */
@Composable
private fun Watermark(text: String) {
    Canvas(Modifier.fillMaxSize()) {
        val paint = Paint().apply {
            isAntiAlias = true
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            textSize = maxOf(10.dp.toPx(), size.width * 0.032f)
            color = android.graphics.Color.argb(31, 0, 0, 0)
            textAlign = Paint.Align.CENTER
        }
        for (row in 0 until 4) {
            for (column in 0 until 2) {
                val x = size.width * (0.28f + 0.46f * column)
                val y = size.height * (0.14f + 0.24f * row)
                drawContext.canvas.nativeCanvas.apply {
                    save()
                    rotate(-30f, x, y)
                    drawText(text, x, y + paint.textSize / 3, paint)
                    restore()
                }
            }
        }
    }
}

@Composable
private fun ErrorCard(text: String, onRetry: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier
            .padding(24.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(VintageColors.paperWarm)
            .padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(text, color = VintageColors.inkDark, fontSize = 14.sp, textAlign = TextAlign.Center)
        TextButton(onClick = onRetry) { Text(stringResource(R.string.book_retry), color = VintageColors.woodDark) }
    }
}

@Composable
private fun TopBar(title: String, onClose: () -> Unit, onContents: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .background(VintageColors.paperWarm.copy(alpha = 0.94f))
            .statusBarsPadding()
            .padding(horizontal = 20.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RoundButton(onClick = onClose) {
            Icon(Icons.Filled.Close, stringResource(R.string.book_close), tint = VintageColors.paper, modifier = Modifier.size(18.dp))
        }
        Text(
            title,
            modifier = Modifier.weight(1f).padding(horizontal = 12.dp),
            textAlign = TextAlign.Center,
            fontFamily = FontFamily.Serif,
            fontSize = 15.sp,
            color = VintageColors.inkDark,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        RoundButton(onClick = onContents) {
            Icon(Icons.AutoMirrored.Filled.List, stringResource(R.string.book_contents), tint = VintageColors.paper, modifier = Modifier.size(20.dp))
        }
    }
}

@Composable
private fun RoundButton(onClick: () -> Unit, content: @Composable () -> Unit) {
    Box(
        Modifier
            .size(40.dp)
            .clip(CircleShape)
            .background(VintageColors.sageDark)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { content() }
}

@Composable
private fun BottomBar(page: Int, pageCount: Int, lastPage: Int, onPage: (Int) -> Unit, onPageLabel: () -> Unit) {
    var dragging by remember { mutableStateOf<Float?>(null) }
    val shown = dragging?.roundToInt() ?: page
    Column(
        Modifier
            .fillMaxWidth()
            .background(VintageColors.paperWarm.copy(alpha = 0.94f))
            .navigationBarsPadding()
            .padding(horizontal = 20.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Slider(
            value = (dragging ?: page.toFloat()).coerceIn(1f, pageCount.toFloat()),
            onValueChange = { dragging = it.coerceAtMost(lastPage.toFloat()) },
            onValueChangeFinished = {
                dragging?.let { onPage(it.roundToInt()) }
                dragging = null
            },
            valueRange = 1f..pageCount.toFloat(),
            colors = SliderDefaults.colors(
                thumbColor = VintageColors.woodDark,
                activeTrackColor = VintageColors.wood,
                inactiveTrackColor = VintageColors.woodSoft.copy(alpha = 0.5f),
            ),
        )
        Text(
            stringResource(R.string.book_page_of, shown, pageCount),
            color = VintageColors.inkSoft,
            fontSize = 13.sp,
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .clickable(onClick = onPageLabel)
                .padding(horizontal = 12.dp, vertical = 6.dp),
        )
    }
}

@Composable
private fun PageDialog(pageCount: Int, onGo: (Int) -> Unit, onDismiss: () -> Unit) {
    var text by remember { mutableStateOf("") }
    val number = BookReaderModel.pageNumber(text)?.takeIf { it in 1..pageCount }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = VintageColors.paperWarm,
        title = { Text(stringResource(R.string.book_go_to_page), fontFamily = FontFamily.Serif, color = VintageColors.inkDark) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { new -> text = new.filter(Char::isDigit).take(3) },
                singleLine = true,
                placeholder = { Text("1–$pageCount") },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { number?.let(onGo) }),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = VintageColors.woodDark,
                    cursorColor = VintageColors.woodDark,
                ),
            )
        },
        confirmButton = {
            TextButton(onClick = { number?.let(onGo) }, enabled = number != null) {
                Text(stringResource(R.string.book_go), color = if (number != null) VintageColors.woodDark else VintageColors.inkMuted)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.book_cancel), color = VintageColors.inkSoft) } },
    )
}
