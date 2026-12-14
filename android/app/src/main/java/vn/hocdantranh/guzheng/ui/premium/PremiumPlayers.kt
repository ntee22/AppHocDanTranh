package vn.hocdantranh.guzheng.ui.premium

import android.content.Context
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Spacer
import androidx.compose.material.icons.filled.Forward10
import androidx.compose.material.icons.filled.Replay10
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import kotlin.math.abs
import kotlin.math.roundToInt
import android.view.View
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException as PlayerException
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import kotlin.random.Random
import kotlinx.coroutines.delay
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.premium.PlaybackCoordinator
import vn.hocdantranh.guzheng.data.premium.PlaybackError
import vn.hocdantranh.guzheng.data.premium.PlaybackException
import vn.hocdantranh.guzheng.data.premium.PlaybackGrant
import vn.hocdantranh.guzheng.data.premium.PlaybackKind
import vn.hocdantranh.guzheng.data.premium.PlaybackService
import vn.hocdantranh.guzheng.data.premium.PremiumSong
import vn.hocdantranh.guzheng.ui.billing.findActivity
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/** What a premium player is doing, shared by the video and the beat. */
private class PlayerState(val player: ExoPlayer) {
    var grant by mutableStateOf<PlaybackGrant?>(null)
    var error by mutableStateOf<PlaybackError?>(null)
    var isPlaying by mutableStateOf(false)
    var isMuted by mutableStateOf(false)
    var attempt by mutableIntStateOf(0)

    fun retry() {
        error = null
        grant = null
        attempt++
    }

    fun toggleMute() {
        isMuted = !isMuted
        player.volume = if (isMuted) 0f else 1f
    }

    fun togglePlay() {
        if (player.isPlaying) {
            player.pause()
        } else {
            if (player.playbackState == Player.STATE_ENDED) player.seekTo(0)
            player.play()
        }
    }
}

/** An ExoPlayer that fetches its own signed URL and lives as long as the screen. */
@Composable
private fun rememberPremiumPlayer(song: PremiumSong, kind: PlaybackKind): PlayerState {
    val context: Context = LocalContext.current
    val state = remember(song.id, kind) {
        val player = ExoPlayer.Builder(context.applicationContext).build()
        player.setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).build(),
            /* handleAudioFocus = */ true,
        )
        PlayerState(player)
    }

    DisposableEffect(state) {
        val id = "${song.id}-$kind"
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                state.isPlaying = isPlaying
                if (isPlaying) PlaybackCoordinator.didStartPlaying(id)
            }

            override fun onPlayerError(error: PlayerException) {
                state.error = PlaybackError.UNAVAILABLE
            }
        }
        state.player.addListener(listener)
        PlaybackCoordinator.register(id) { state.player.pause() }
        onDispose {
            PlaybackCoordinator.unregister(id)
            state.player.removeListener(listener)
            state.player.release()
        }
    }

    LaunchedEffect(state, state.attempt) {
        try {
            val grant = PlaybackService.grant(context, song, kind)
            state.grant = grant
            state.player.setMediaItem(MediaItem.fromUri(grant.url))
            state.player.prepare()
        } catch (e: PlaybackException) {
            state.error = e.error
        }
    }

    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { state.player.pause() }
    return state
}

/** Blocks screenshots and screen recording while the paid content is on screen. */
@Composable
fun SecureScreen() {
    val context = LocalContext.current
    DisposableEffect(Unit) {
        val window = context.findActivity()?.window
        window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        onDispose { window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE) }
    }
}

/** The full tutorial: system controls, a mute button, fullscreen, and the buyer's watermark. */
@Composable
fun PremiumVideo(song: PremiumSong, modifier: Modifier = Modifier) {
    val state = rememberPremiumPlayer(song, PlaybackKind.VIDEO)
    var fullscreen by remember { mutableStateOf(false) }

    Box(modifier.background(Color.Black), contentAlignment = Alignment.Center) {
        val grant = state.grant
        when {
            state.error != null -> PlayerError(state.error!!, state::retry)
            grant == null -> CircularProgressIndicator(color = VintageColors.paper)
            !fullscreen -> VideoSurface(state, grant.watermarkId, fullscreen = false) { fullscreen = true }
        }
    }

    val grant = state.grant
    if (fullscreen && grant != null) {
        Dialog(
            onDismissRequest = { fullscreen = false },
            // The dialog is its own window: it needs its own screenshot block.
            properties = DialogProperties(
                usePlatformDefaultWidth = false,
                decorFitsSystemWindows = true,
                securePolicy = SecureFlagPolicy.SecureOn,
            ),
        ) {
            BackHandler { fullscreen = false }
            Box(Modifier.fillMaxSize().swipeDownToClose { fullscreen = false }.background(Color.Black)) {
                VideoSurface(state, grant.watermarkId, fullscreen = true) { fullscreen = false }
            }
        }
    }
}

/**
 * Swipe down to close, as in other video players. Watches on the initial pass because the
 * PlayerView underneath takes every touch; a plain tap and sideways scrubbing pass through.
 */
@Composable
private fun Modifier.swipeDownToClose(onClose: () -> Unit): Modifier {
    var offset by remember { mutableFloatStateOf(0f) }
    return this
        .offset { IntOffset(0, offset.roundToInt()) }
        .pointerInput(Unit) {
            val closeAfter = 120.dp.toPx()
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                var dragging = false
                var total = Offset.Zero
                while (true) {
                    val change = awaitPointerEvent(PointerEventPass.Initial).changes
                        .firstOrNull { it.id == down.id } ?: break
                    if (!change.pressed) {
                        if (dragging) change.consume()
                        break
                    }
                    // Deltas, not positions: this box moves with the finger.
                    total += change.positionChange()
                    if (!dragging && total.getDistance() > viewConfiguration.touchSlop) {
                        if (total.y <= abs(total.x)) break
                        dragging = true
                    }
                    if (dragging) {
                        offset = total.y.coerceAtLeast(0f)
                        change.consume()
                    }
                }
                if (dragging && offset > closeAfter) onClose()
                offset = 0f
            }
        }
}

@Composable
private fun VideoSurface(
    state: PlayerState,
    watermarkId: String,
    fullscreen: Boolean,
    onToggleFullscreen: () -> Unit,
) {
    var controlsVisible by remember { mutableStateOf(true) }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { context ->
                PlayerView(context).apply {
                    player = state.player
                    setShowNextButton(false)
                    setShowPreviousButton(false)
                    controllerShowTimeoutMs = 3_000
                    setControllerVisibilityListener(
                        PlayerView.ControllerVisibilityListener { controlsVisible = it == View.VISIBLE }
                    )
                    setFullscreenButtonClickListener { onToggleFullscreen() }
                    keepScreenOn = true
                }
            },
            onRelease = { it.player = null },
        )

        // The tag moves so it can't be cropped out of a recording made with another camera.
        var spot by remember { mutableIntStateOf(0) }
        LaunchedEffect(Unit) {
            while (true) {
                delay(8_000)
                spot = Random.nextInt(4)
            }
        }
        val right = maxWidth - 110.dp
        val middle = maxHeight * 0.4f
        Text(
            watermarkId,
            color = Color.White.copy(alpha = 0.4f),
            fontSize = 12.sp,
            fontFamily = FontFamily.Monospace,
            modifier = Modifier
                .offset(x = if (spot % 2 == 0) 16.dp else right, y = if (spot < 2) 56.dp else middle)
                .clip(RoundedCornerShape(6.dp))
                .background(Color.Black.copy(alpha = 0.3f))
                .padding(8.dp),
        )

        // Hides together with the player's own controls, so the picture stays clear.
        if (controlsVisible) {
            Box(Modifier.align(Alignment.TopEnd).padding(10.dp)) { MuteButton(state) }
        }
    }
}

@Composable
private fun MuteButton(state: PlayerState) {
    Box(
        Modifier
            .size(36.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.5f))
            .clickable(onClick = state::toggleMute),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            if (state.isMuted) Icons.AutoMirrored.Filled.VolumeOff else Icons.AutoMirrored.Filled.VolumeUp,
            contentDescription = stringResource(if (state.isMuted) R.string.premium_unmute else R.string.premium_mute),
            tint = Color.White,
            modifier = Modifier.size(18.dp),
        )
    }
}

@Composable
private fun PlayerError(error: PlaybackError, onRetry: () -> Unit) {
    Column(
        Modifier.padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(stringResource(error.message), color = Color.White, fontSize = 13.sp, textAlign = TextAlign.Center)
        TextButton(onClick = onRetry) {
            Text(stringResource(R.string.premium_retry), color = VintageColors.vintageGold, fontWeight = FontWeight.Bold)
        }
    }
}

/** The backing beat: an MP4 with a still picture, so only the sound is used. */
@Composable
fun PremiumBeatCard(song: PremiumSong, modifier: Modifier = Modifier) {
    val state = rememberPremiumPlayer(song, PlaybackKind.BEAT)
    val shape = RoundedCornerShape(14.dp)
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(VintageColors.paper)
            .border(1.dp, VintageColors.vintageGold.copy(alpha = 0.4f), shape)
            .padding(horizontal = 14.dp, vertical = 12.dp),
    ) {
        BeatHeader(state)
        if (state.grant != null && state.error == null) BeatProgress(state)
    }
}

@Composable
private fun BeatHeader(state: PlayerState) {
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Icon(Icons.Filled.GraphicEq, null, tint = VintageColors.woodDark)
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.premium_beat_title), color = VintageColors.inkDark, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(
                stringResource(state.error?.message ?: R.string.premium_beat_body),
                color = VintageColors.inkMuted,
                fontSize = 12.sp,
            )
        }
        when {
            state.error != null -> TextButton(onClick = state::retry) { Text(stringResource(R.string.premium_retry)) }
            state.grant == null -> CircularProgressIndicator(Modifier.size(24.dp), color = VintageColors.woodDark)
            else -> Box(
                Modifier
                    .size(44.dp)
                    .clip(CircleShape)
                    .background(VintageColors.woodDark)
                    .clickable(onClick = state::togglePlay),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    if (state.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                    contentDescription = stringResource(if (state.isPlaying) R.string.premium_pause else R.string.premium_play),
                    tint = VintageColors.paper,
                )
            }
        }
    }
}

/** Drag or tap to any point of the beat; ±10 s buttons to hear a phrase again. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun BeatProgress(state: PlayerState) {
    var position by remember { mutableLongStateOf(0L) }
    var duration by remember { mutableLongStateOf(0L) }
    // Where the thumb is while held, so the playhead doesn't pull it back.
    var scrubbing by remember { mutableStateOf<Float?>(null) }
    LaunchedEffect(state) {
        while (true) {
            position = state.player.currentPosition
            duration = state.player.duration.takeIf { it != C.TIME_UNSET } ?: 0L
            delay(250)
        }
    }
    if (duration <= 0) return

    fun seek(to: Long) {
        position = to.coerceIn(0, duration)
        state.player.seekTo(position)
    }

    val shown = scrubbing?.toLong() ?: position
    val label = stringResource(R.string.premium_beat_position)
    Slider(
        value = shown.toFloat(),
        valueRange = 0f..duration.toFloat(),
        onValueChange = { scrubbing = it },
        onValueChangeFinished = {
            scrubbing?.let { seek(it.toLong()) }
            scrubbing = null
        },
        thumb = { GlassBead(held = scrubbing != null) },
        track = { LiquidTrack(fraction = (shown.toFloat() / duration).coerceIn(0f, 1f), held = scrubbing != null) },
        modifier = Modifier.semantics { contentDescription = label },
    )
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        TimeLabel(shown)
        Spacer(Modifier.weight(1f))
        IconButton(onClick = { seek(position - 10_000) }) {
            Icon(Icons.Filled.Replay10, stringResource(R.string.premium_back_10), tint = VintageColors.woodDark)
        }
        IconButton(onClick = { seek(position + 10_000) }) {
            Icon(Icons.Filled.Forward10, stringResource(R.string.premium_forward_10), tint = VintageColors.woodDark)
        }
        Spacer(Modifier.weight(1f))
        TimeLabel(duration)
    }
}

/** The look of iOS Liquid Glass: a frosted tube with the played part as a warm liquid. */
@Composable
private fun LiquidTrack(fraction: Float, held: Boolean) {
    val height by animateDpAsState(if (held) 16.dp else 12.dp, label = "track")
    val pill = RoundedCornerShape(50)
    Box(
        Modifier
            .fillMaxWidth()
            .height(height)
            .clip(pill)
            .background(VintageColors.vintageGold.copy(alpha = 0.18f))
            .border(1.dp, VintageColors.vintageGold.copy(alpha = 0.4f), pill)
    ) {
        Box(
            Modifier
                .fillMaxWidth(fraction)
                .fillMaxHeight()
                .clip(pill)
                .background(Brush.horizontalGradient(listOf(VintageColors.vintageGold, VintageColors.woodDark)))
        ) {
            // The light catching the liquid.
            Box(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 5.dp, vertical = 2.dp)
                    .height(3.dp)
                    .clip(pill)
                    .background(Color.White.copy(alpha = 0.35f))
            )
        }
    }
}

@Composable
private fun GlassBead(held: Boolean) {
    val scale by animateFloatAsState(if (held) 1.3f else 1f, label = "bead")
    Box(
        Modifier
            .size(24.dp)
            .scale(scale)
            .shadow(4.dp, CircleShape)
            .clip(CircleShape)
            .background(Brush.verticalGradient(listOf(Color.White, VintageColors.paperWarm)))
            .border(1.5.dp, Color.White, CircleShape)
    )
}

@Composable
private fun TimeLabel(millis: Long) {
    val seconds = millis / 1_000
    Text(
        "%d:%02d".format(seconds / 60, seconds % 60),
        color = VintageColors.inkMuted,
        fontSize = 12.sp,
        fontFamily = FontFamily.Monospace,
    )
}
