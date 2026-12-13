package vn.hocdantranh.guzheng.ui.book

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** Where the card drew the book when it was tapped, in window pixels; the reader flies it from there. */
object BookOpening {
    var startBounds: Rect? = null

    /** Takes the bounds once, so coming back to the reader later does not replay the flight. */
    fun take(): Rect? = startBounds.also { startBounds = null }
}

/** Height over width of the cover. */
private const val COVER_ASPECT = 1600f / 1131f

/**
 * The book leaves the card, turns to face the reader and its cover opens; then [onFinished]
 * lets the reader take over. Mirrors iOS `BookOpeningView`. Skipped when animations are off.
 */
@Composable
fun BookOpeningOverlay(start: Rect, onReveal: () -> Unit, onFinished: () -> Unit) {
    val context = LocalContext.current
    val animationsOff = remember {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
    val flight = remember { Animatable(0f) }
    val cover = remember { Animatable(0f) }
    val fade = remember { Animatable(1f) }
    var origin by remember { mutableStateOf<Offset?>(null) }

    LaunchedEffect(origin) {
        if (origin == null) return@LaunchedEffect
        if (animationsOff) {
            onReveal()
            onFinished()
            return@LaunchedEffect
        }
        flight.animateTo(1f, tween(500, easing = FastOutSlowInEasing))
        cover.animateTo(1f, tween(550, easing = FastOutSlowInEasing))
        onReveal()
        fade.animateTo(0f, tween(300))
        onFinished()
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .onGloballyPositioned { if (origin == null) origin = it.positionInWindow() }
            .alpha(fade.value)
            .background(VintageColors.paperDeep.copy(alpha = flight.value)),
    ) {
        val at = origin ?: return@BoxWithConstraints
        val density = LocalDensity.current
        val screenW = constraints.maxWidth.toFloat()
        val screenH = constraints.maxHeight.toFloat()
        // Big and centred, with room for the cover to swing open to the left.
        val endH = minOf(screenH * 0.62f, screenW * 0.42f * COVER_ASPECT)
        val endW = endH / COVER_ASPECT
        val end = Rect(Offset(screenW / 2, (screenH - endH) / 2), androidx.compose.ui.geometry.Size(endW, endH))
        val from = start.translate(-at)
        val t = flight.value
        fun lerp(a: Float, b: Float) = a + (b - a) * t
        val left = lerp(from.left, end.left)
        val top = lerp(from.top, end.top)
        val width = lerp(from.width, end.width)
        val height = lerp(from.height, end.height)

        Box(
            Modifier
                .offset { IntOffset(left.roundToInt(), top.roundToInt()) }
                .size(with(density) { width.toDp() }, with(density) { height.toDp() })
                .graphicsLayer {
                    rotationZ = -5f * (1 - t)
                    rotationY = -16f * (1 - t)
                    cameraDistance = 12f * density.density
                },
        ) {
            // The first page, uncovered as the cover opens.
            Image(
                painter = painterResource(R.drawable.book_first_page),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .shadow(10.dp)
                    .background(Color.White),
            )
            val angle = -180f * cover.value
            Box(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        rotationY = angle
                        transformOrigin = TransformOrigin(0f, 0.5f)
                        cameraDistance = 12f * density.density
                    },
            ) {
                // Past the spine the reader sees the inside of the cover, plain paper.
                if (angle > -90f) {
                    Image(
                        painter = painterResource(R.drawable.book_cover),
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize().shadow(6.dp),
                    )
                } else {
                    Box(Modifier.fillMaxSize().background(VintageColors.paper))
                }
            }
        }
    }
}
