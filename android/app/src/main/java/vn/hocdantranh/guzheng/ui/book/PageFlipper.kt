package vn.hocdantranh.guzheng.ui.book

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import vn.hocdantranh.guzheng.data.book.BookSequence

private const val TURN_MS = 380
private const val MAX_ZOOM = 5f
private const val DOUBLE_TAP_ZOOM = 2.5f

/**
 * The open book. A horizontal drag turns the leaf around the spine, following the finger; a
 * pinch or a double tap zooms, and while zoomed a drag pans the page and never turns it.
 * A tap on the outer fifth of the screen turns the page, elsewhere it calls [onTap].
 *
 * On a spread the right page's front lifts off and, past the spine, its back (the next left
 * page) lands on the left, as one leaf of a printed book. A single page swings away around
 * its left edge, over the page under it.
 */
@Composable
fun PageFlipper(
    sequence: BookSequence,
    page: Int,
    onPageChange: (Int) -> Unit,
    onTap: () -> Unit,
    side: @Composable (side: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (sequence.layout.isSpread) {
        SpreadFlipper(sequence, page, onPageChange, onTap, side, modifier)
    } else {
        CurlFlipper(sequence, page, onPageChange, onTap, side, modifier)
    }
}

/** Two facing pages; the leaf turns in 3D around the spine. */
@Composable
private fun SpreadFlipper(
    sequence: BookSequence,
    page: Int,
    onPageChange: (Int) -> Unit,
    onTap: () -> Unit,
    side: @Composable (side: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val progress = remember { Animatable(0f) }
    // True for the instant between landing on the new page and resetting the turn, so that frame
    // draws the new page at rest instead of the turn starting over from it.
    var landed by remember { mutableStateOf(false) }
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    val scope = rememberCoroutineScope()
    val currentPage by rememberUpdatedState(page)
    val currentSequence by rememberUpdatedState(sequence)
    val currentOnPageChange by rememberUpdatedState(onPageChange)
    val currentOnTap by rememberUpdatedState(onTap)
    val touchSlop = LocalViewConfiguration.current.touchSlop
    val doubleTapMs = LocalViewConfiguration.current.doubleTapTimeoutMillis
    // Far enough that the turning leaf keeps a gentle perspective on a big screen.
    val cameraDistance = 16f * LocalDensity.current.density

    LaunchedEffect(page) {
        scale = 1f
        offset = Offset.Zero
    }

    suspend fun settle(direction: Int) {
        val target = if (direction > 0) currentSequence.next(currentPage) else currentSequence.previous(currentPage)
        if (direction == 0 || target == null) {
            progress.animateTo(0f, tween(TURN_MS / 2))
            return
        }
        progress.animateTo(direction.toFloat(), tween((TURN_MS * (1 - abs(progress.value))).toInt().coerceAtLeast(60)))
        Snapshot.withMutableSnapshot {
            currentOnPageChange(target)
            landed = true
        }
        progress.snapTo(0f)
        landed = false
    }

    BoxWithConstraints(modifier.fillMaxSize()) {
        val width = constraints.maxWidth.toFloat()
        val height = constraints.maxHeight.toFloat()
        val isSpread = sequence.layout.isSpread
        val halfWidth = maxWidth / 2

        fun clampOffset(value: Offset, zoom: Float): Offset {
            val maxX = width * (zoom - 1) / 2
            val maxY = height * (zoom - 1) / 2
            return Offset(value.x.coerceIn(-maxX, maxX), value.y.coerceIn(-maxY, maxY))
        }

        var pendingTap: Job? by remember { mutableStateOf(null) }

        val gestures = Modifier.pointerInput(width, height, isSpread) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                val velocity = VelocityTracker()
                var mode = 0 // 0 undecided, 1 turning, 2 zooming or panning
                var travelled = Offset.Zero
                var multiTouch = false
                val turnable = progress.value == 0f && !progress.isRunning
                while (true) {
                    val event = awaitPointerEvent(PointerEventPass.Main)
                    val pressed = event.changes.filter { it.pressed }
                    if (pressed.isEmpty()) break
                    if (pressed.size > 1) {
                        multiTouch = true
                        if (mode == 1) scope.launch { settle(0) }
                        mode = 2
                        val zoomChange = event.calculateZoom()
                        val pan = event.calculatePan()
                        val centroid = event.calculateCentroid() - Offset(width / 2, height / 2)
                        val newScale = (scale * zoomChange).coerceIn(1f, MAX_ZOOM)
                        val applied = newScale / scale
                        offset = clampOffset((offset - centroid) * applied + centroid + pan, newScale)
                        scale = newScale
                        event.changes.forEach { it.consume() }
                        continue
                    }
                    val change = pressed.first()
                    val delta = change.positionChange()
                    travelled += delta
                    velocity.addPosition(change.uptimeMillis, change.position)
                    if (mode == 0 && travelled.getDistance() > touchSlop) {
                        mode = if (scale > 1.01f || multiTouch || !turnable || abs(travelled.x) < abs(travelled.y)) 2 else 1
                    }
                    when (mode) {
                        1 -> {
                            val raw = progress.value - delta.x / (width * if (isSpread) 0.5f else 0.85f)
                            val min = if (currentSequence.previous(currentPage) != null) -1f else 0f
                            val max = if (currentSequence.next(currentPage) != null) 1f else 0f
                            scope.launch { progress.snapTo(raw.coerceIn(min, max)) }
                            change.consume()
                        }
                        2 -> if (scale > 1.01f) {
                            offset = clampOffset(offset + delta, scale)
                            change.consume()
                        }
                    }
                }
                when {
                    mode == 1 -> {
                        val vx = velocity.calculateVelocity().x
                        val p = progress.value
                        val direction = when {
                            vx < -800 && p > 0 -> 1
                            vx > 800 && p < 0 -> -1
                            p > 0.5f -> 1
                            p < -0.5f -> -1
                            else -> 0
                        }
                        scope.launch { settle(direction) }
                    }
                    mode == 0 && !multiTouch -> {
                        val at = down.position
                        if (pendingTap?.isActive == true) {
                            // Double tap: zoom in at the finger, or back out.
                            pendingTap?.cancel()
                            pendingTap = null
                            if (scale > 1.01f) {
                                scale = 1f
                                offset = Offset.Zero
                            } else {
                                val centred = at - Offset(width / 2, height / 2)
                                scale = DOUBLE_TAP_ZOOM
                                offset = clampOffset(-centred * (DOUBLE_TAP_ZOOM - 1), DOUBLE_TAP_ZOOM)
                            }
                        } else {
                            pendingTap = scope.launch {
                                delay(doubleTapMs)
                                when {
                                    scale > 1.01f -> currentOnTap()
                                    at.x < width * 0.2f -> settle(-1)
                                    at.x > width * 0.8f -> settle(1)
                                    else -> currentOnTap()
                                }
                            }
                        }
                    }
                }
            }
        }

        val p = if (landed) 0f else progress.value
        val current = sequence.sides(page)
        val forward = p > 0
        val amount = abs(p)
        val target = when {
            p > 0 -> sequence.next(page)
            p < 0 -> sequence.previous(page)
            else -> null
        }
        val other = target?.let { sequence.sides(it) }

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
            if (isSpread) {
                // What lies flat: the far side of the turn shows through on the side the leaf left.
                val flatLeft = if (other != null && !forward) other[0] else current[0]
                val flatRight = if (other != null && forward) other[1] else current[1]
                Row(Modifier.fillMaxSize()) {
                    Box(Modifier.width(halfWidth).fillMaxHeight()) { side(flatLeft) }
                    Box(Modifier.width(halfWidth).fillMaxHeight()) { side(flatRight) }
                }
                SpineShade(Modifier.align(Alignment.Center).width(halfWidth / 6).fillMaxHeight())
                if (other != null && amount > 0f) {
                    // Forward: front = current right page, back = next left page. Backward mirrors it.
                    val front = if (forward) current[1] else current[0]
                    val back = if (forward) other[0] else other[1]
                    val onFront = amount < 0.5f
                    val angle = if (onFront) 180f * amount else 180f * (1 - amount)
                    val onRight = forward == onFront
                    Leaf(
                        rotation = if (onRight) -angle else angle,
                        origin = if (onRight) TransformOrigin(0f, 0.5f) else TransformOrigin(1f, 0.5f),
                        cameraDistance = cameraDistance,
                        modifier = Modifier.align(if (onRight) Alignment.CenterEnd else Alignment.CenterStart)
                            .width(halfWidth).fillMaxHeight(),
                    ) { side(if (onFront) front else back) }
                }
            } else {
                val under = if (forward && other != null) other[0] else current[0]
                Box(Modifier.fillMaxSize()) { side(under) }
                if (other != null && amount > 0f) {
                    // Forward: this page swings away. Backward: the previous one swings back in.
                    val swinging = if (forward) current[0] else other[0]
                    val angle = -90f * if (forward) amount else 1 - amount
                    Leaf(angle, TransformOrigin(0f, 0.5f), cameraDistance, Modifier.fillMaxSize()) { side(swinging) }
                }
            }
        }
    }
}

@Composable
private fun Leaf(
    rotation: Float,
    origin: TransformOrigin,
    cameraDistance: Float,
    modifier: Modifier,
    content: @Composable () -> Unit,
) {
    val shade = (sin(abs(rotation) * PI / 180).toFloat() * 0.35f).coerceIn(0f, 0.35f)
    Box(
        modifier.graphicsLayer {
            rotationY = rotation
            transformOrigin = origin
            this.cameraDistance = cameraDistance
        },
    ) {
        content()
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = shade)))
    }
}

@Composable
private fun SpineShade(modifier: Modifier) {
    Box(
        modifier.background(
            Brush.horizontalGradient(
                0f to Color.Transparent,
                0.5f to Color.Black.copy(alpha = 0.16f),
                1f to Color.Transparent,
            ),
        ),
    )
}
