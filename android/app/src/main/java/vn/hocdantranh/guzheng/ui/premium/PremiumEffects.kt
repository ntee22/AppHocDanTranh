package vn.hocdantranh.guzheng.ui.premium

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.ui.theme.VintageColors

private data class Burst(val x: Float, val y: Float, val start: Float, val color: Color, val turn: Float)

/** Fireworks and a banner, played once when a song has just been unlocked. */
@Composable
fun UnlockCelebration(onFinished: () -> Unit, modifier: Modifier = Modifier, body: String? = null) {
    val progress = remember { Animatable(0f) }
    val bursts = remember {
        val colors = listOf(VintageColors.vintageGold, Color(0xFFE0574A), Color(0xFF3FA796), Color(0xFFF2A65A))
        List(10) { i ->
            Burst(
                x = 0.15f + Random.nextFloat() * 0.7f,
                y = 0.12f + Random.nextFloat() * 0.55f,
                start = i * 0.07f,
                color = colors[i % colors.size],
                turn = Random.nextFloat(),
            )
        }
    }
    // Play's purchase sheet is often still on screen when the purchase arrives: wait until the
    // app is in front again, or the whole show plays behind the sheet.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val inFront by lifecycle.currentStateFlow.collectAsState()
    val started = inFront.isAtLeast(Lifecycle.State.RESUMED) || progress.value > 0f
    LaunchedEffect(started) {
        if (!started) return@LaunchedEffect
        progress.animateTo(1f, tween(durationMillis = 3_500, easing = LinearEasing))
        onFinished()
    }
    if (!started) return

    Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            bursts.forEach { burst ->
                val t = ((progress.value - burst.start) / 0.35f)
                if (t <= 0f || t >= 1f) return@forEach
                val centre = Offset(size.width * burst.x, size.height * burst.y)
                val radius = size.minDimension * 0.34f * (1f - (1f - t) * (1f - t))
                repeat(28) { k ->
                    val angle = (k / 28f + burst.turn) * 2 * Math.PI.toFloat()
                    val reach = radius * if (k % 2 == 0) 1f else 0.62f
                    drawCircle(
                        color = burst.color.copy(alpha = 1f - t),
                        radius = 4.dp.toPx() * (1f - t * 0.5f),
                        center = centre + Offset(cos(angle) * reach, sin(angle) * reach + t * t * 40.dp.toPx()),
                    )
                }
            }
        }
        Column(
            Modifier
                .clip(RoundedCornerShape(18.dp))
                .background(VintageColors.paperWarm.copy(alpha = 0.96f))
                .padding(horizontal = 30.dp, vertical = 18.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                stringResource(R.string.premium_unlocked_title),
                color = VintageColors.woodDark,
                fontSize = 24.sp,
                fontWeight = FontWeight.Bold,
                fontFamily = FontFamily.Serif,
            )
            Text(body ?: stringResource(R.string.premium_unlocked_body), color = VintageColors.inkSoft, fontSize = 14.sp)
        }
    }
}
