package vn.hocdantranh.guzheng.ui.book

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.unit.dp
import eu.wewox.pagecurl.ExperimentalPageCurlApi
import eu.wewox.pagecurl.config.PageCurlConfig
import eu.wewox.pagecurl.config.rememberPageCurlConfig
import eu.wewox.pagecurl.page.PageCurl
import eu.wewox.pagecurl.page.rememberPageCurlState
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import vn.hocdantranh.guzheng.data.book.BookSequence

private const val CURL_MAX_ZOOM = 5f
private const val CURL_DOUBLE_TAP_ZOOM = 2.5f

/**
 * One page at a time. The page curls up under the finger, paper-like, and its back shows
 * faintly through, as the iOS reader does. Pinch or double tap zooms; while zoomed a drag pans
 * and never turns. A tap on the outer fifth turns the page, elsewhere it calls [onTap].
 */
@OptIn(ExperimentalPageCurlApi::class)
@Composable
internal fun CurlFlipper(
    sequence: BookSequence,
    page: Int,
    onPageChange: (Int) -> Unit,
    onTap: () -> Unit,
    side: @Composable (side: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    // Sides 1…lastSide; the curl counts from 0.
    val count = sequence.lastSide
    val shown = sequence.sides(page).first()
    val state = rememberPageCurlState(initialCurrent = shown - 1)
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    val zoomed = scale > 1.01f
    val config = rememberPageCurlConfig(
        backPageColor = Color.White,
        backPageContentAlpha = 0.12f,
        shadowAlpha = 0.25f,
        shadowRadius = 18.dp,
        // The drag starts anywhere on the page and follows the finger; taps are handled below.
        dragInteraction = PageCurlConfig.GestureDragInteraction(),
        tapForwardEnabled = false,
        tapBackwardEnabled = false,
        tapCustomEnabled = false,
    )
    config.dragForwardEnabled = !zoomed
    config.dragBackwardEnabled = !zoomed

    val scope = rememberCoroutineScope()
    val currentOnPageChange by rememberUpdatedState(onPageChange)
    val currentOnTap by rememberUpdatedState(onTap)
    val currentShown by rememberUpdatedState(shown)
    val touchSlop = LocalViewConfiguration.current.touchSlop
    val doubleTapMs = LocalViewConfiguration.current.doubleTapTimeoutMillis

    // A turn tells the reader; a jump from the contents or the slider moves the curl.
    LaunchedEffect(state) {
        snapshotFlow { state.current }.collect { index ->
            if (index + 1 != currentShown) currentOnPageChange(index + 1)
        }
    }
    LaunchedEffect(shown, count) {
        if (state.current != shown - 1) state.snapTo(shown - 1)
    }
    LaunchedEffect(shown) {
        scale = 1f
        offset = Offset.Zero
    }

    BoxWithConstraints(modifier.fillMaxSize()) {
        val width = constraints.maxWidth.toFloat()
        val height = constraints.maxHeight.toFloat()

        fun clampOffset(value: Offset, zoom: Float): Offset {
            val maxX = width * (zoom - 1) / 2
            val maxY = height * (zoom - 1) / 2
            return Offset(value.x.coerceIn(-maxX, maxX), value.y.coerceIn(-maxY, maxY))
        }

        var pendingTap: Job? by remember { mutableStateOf(null) }

        // Seen before the curl: pinches and zoomed drags are taken here, plain drags go on to the curl.
        val gestures = Modifier.pointerInput(width, height) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                var travelled = Offset.Zero
                var multiTouch = false
                while (true) {
                    val event = awaitPointerEvent(PointerEventPass.Initial)
                    val pressed = event.changes.filter { it.pressed }
                    if (pressed.isEmpty()) break
                    if (pressed.size > 1) {
                        multiTouch = true
                        val zoomChange = event.calculateZoom()
                        val pan = event.calculatePan()
                        val centroid = event.calculateCentroid() - Offset(width / 2, height / 2)
                        val newScale = (scale * zoomChange).coerceIn(1f, CURL_MAX_ZOOM)
                        offset = clampOffset((offset - centroid) * (newScale / scale) + centroid + pan, newScale)
                        scale = newScale
                        event.changes.forEach { it.consume() }
                        continue
                    }
                    val change = pressed.first()
                    travelled += change.positionChange()
                    if (scale > 1.01f) {
                        offset = clampOffset(offset + change.positionChange(), scale)
                        change.consume()
                    }
                }
                if (multiTouch || travelled.getDistance() > touchSlop) return@awaitEachGesture
                val at = down.position
                if (pendingTap?.isActive == true) {
                    pendingTap?.cancel()
                    pendingTap = null
                    if (scale > 1.01f) {
                        scale = 1f
                        offset = Offset.Zero
                    } else {
                        val centred = at - Offset(width / 2, height / 2)
                        scale = CURL_DOUBLE_TAP_ZOOM
                        offset = clampOffset(-centred * (CURL_DOUBLE_TAP_ZOOM - 1), CURL_DOUBLE_TAP_ZOOM)
                    }
                } else {
                    pendingTap = scope.launch {
                        delay(doubleTapMs)
                        when {
                            scale > 1.01f -> currentOnTap()
                            at.x < width * 0.2f -> if (state.current > 0) state.prev()
                            at.x > width * 0.8f -> if (state.current < count - 1) state.next()
                            else -> currentOnTap()
                        }
                    }
                }
            }
        }

        Box(
            Modifier
                .fillMaxSize()
                .then(gestures)
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                    translationX = offset.x
                    translationY = offset.y
                },
        ) {
            PageCurl(count = count, state = state, config = config, modifier = Modifier.fillMaxSize()) { index ->
                Box(Modifier.fillMaxSize()) { side(index + 1) }
            }
        }
    }
}
