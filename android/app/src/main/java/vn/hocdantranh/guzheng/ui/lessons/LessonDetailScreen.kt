package vn.hocdantranh.guzheng.ui.lessons

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import vn.hocdantranh.guzheng.R
import vn.hocdantranh.guzheng.data.lesson.Lesson
import vn.hocdantranh.guzheng.data.lesson.LessonAccess
import vn.hocdantranh.guzheng.data.lesson.LessonExtraVideo
import vn.hocdantranh.guzheng.ui.billing.CoursePurchaseCard
import vn.hocdantranh.guzheng.ui.components.BrushDivider
import vn.hocdantranh.guzheng.ui.components.OverlineLabel
import vn.hocdantranh.guzheng.ui.components.PaperBackground
import vn.hocdantranh.guzheng.ui.components.TwoPaneMinWidth
import vn.hocdantranh.guzheng.ui.components.readableContentWidth
import vn.hocdantranh.guzheng.ui.theme.VintageColors

/**
 * Lesson detail wired to the view model. Records the lesson as opened on first composition,
 * matching the iOS `.onAppear`.
 */
@Composable
fun LessonDetailRoute(
    lessonNumber: Int,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val viewModel: LessonsViewModel = viewModel(factory = LessonsViewModel.factory(context))
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val lesson = state.lessons.firstOrNull { it.lessonNumber == lessonNumber }

    LaunchedEffect(lesson) {
        lesson?.let(viewModel::markOpened)
    }

    if (lesson != null) {
        LessonDetailScreen(
            lesson = lesson,
            access = state.accessOf(lesson),
            onBack = onBack,
            modifier = modifier,
        )
    }
}

@Composable
fun LessonDetailScreen(
    lesson: Lesson,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    access: LessonAccess = LessonAccess.resolve(lesson, iapEnabled = false, ownsCourse = false),
    videoContent: @Composable (Lesson) -> Unit = { YouTubeLessonPlayer(it.videoId) },
) {
    Box(modifier.fillMaxSize()) {
        PaperBackground()

        BoxWithConstraints(Modifier.fillMaxSize()) {
            if (maxWidth >= TwoPaneMinWidth) {
                // Side by side: the video and its status on the left, the lesson text
                // scrolling on its own on the right.
                Column(Modifier.fillMaxSize()) {
                    DetailTopBar(lesson = lesson, onBack = onBack)

                    Row(
                        Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .padding(horizontal = 24.dp)
                            .padding(top = 8.dp, bottom = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(24.dp),
                    ) {
                        // Left pane scrolls on its own: the main video, the extra videos and the
                        // fun fact stack here so a tall inner display isn't left half empty.
                        Column(
                            Modifier
                                .weight(0.55f)
                                .fillMaxHeight()
                                .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(20.dp),
                        ) {
                            if (access.isPlayable) {
                                Box(
                                    Modifier
                                        .fillMaxWidth()
                                        .aspectRatio(16f / 9f)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(Color.Black)
                                ) {
                                    videoContent(lesson)
                                }
                            } else {
                                LockedOrComingSoon(access)
                            }
                            StatusLine(lesson, access, topPadding = 0.dp)
                            if (access.isPlayable) {
                                lesson.extraVideos.forEach { ExtraVideoCard(it) }
                            }
                            lesson.funFact?.let { FunFactCard(it) }
                        }

                        Column(
                            Modifier
                                .weight(0.45f)
                                .fillMaxHeight()
                                .verticalScroll(rememberScrollState())
                        ) {
                            DetailBody(lesson, access, showStatusLine = false, horizontalPadding = 0.dp, showExtras = false, showFunFact = false)
                        }
                    }
                }
            } else {
                Column(Modifier.readableContentWidth()) {
                    DetailTopBar(lesson = lesson, onBack = onBack)

                    LazyColumn(Modifier.fillMaxSize()) {
                        item {
                            if (access.isPlayable) {
                                Box(
                                    Modifier
                                        .fillMaxWidth()
                                        .aspectRatio(16f / 9f)
                                        .background(Color.Black)
                                ) {
                                    videoContent(lesson)
                                }
                            } else {
                                LockedOrComingSoon(access)
                            }
                        }
                        item { DetailBody(lesson, access) }
                    }
                }
            }
        }
    }
}

/** What takes the player's place when the lesson cannot be played. */
@Composable
private fun LockedOrComingSoon(access: LessonAccess) {
    if (access == LessonAccess.LOCKED) {
        // Unreachable while FeatureFlags.IAP_ENABLED is false — resolve()
        // never returns LOCKED then.
        CoursePurchaseCard()
    } else {
        ComingSoonCard()
    }
}

// ---- Top bar ----

@Composable
private fun DetailTopBar(lesson: Lesson, onBack: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .background(VintageColors.paper.copy(alpha = 0.95f))
            .padding(horizontal = 4.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack) {
            Icon(
                imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                contentDescription = stringResource(R.string.lesson_back),
                tint = VintageColors.inkDark,
            )
        }

        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            val number = "%02d".format(lesson.lessonNumber)
            OverlineLabel(
                text = if (lesson.duration.isBlank()) {
                    stringResource(R.string.lesson_detail_prefix_no_duration, number)
                } else {
                    stringResource(R.string.lesson_detail_prefix, number, lesson.duration)
                }
            )
        }

        // Balances the back button so the overline stays optically centred.
        Box(Modifier.size(48.dp))
    }
}

// ---- Coming soon ----

@Composable
private fun ComingSoonCard() {
    Column(
        Modifier
            .padding(horizontal = 18.dp)
            .padding(top = 16.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(VintageColors.paper)
            .padding(vertical = 60.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(
            Modifier
                .size(64.dp)
                .clip(CircleShape)
                .background(VintageColors.inkMuted.copy(alpha = 0.18f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.Filled.Lock,
                contentDescription = null,
                tint = VintageColors.inkMuted,
                modifier = Modifier.size(32.dp),
            )
        }

        Text(
            text = stringResource(R.string.lesson_coming_soon_title),
            color = VintageColors.inkDark,
            fontFamily = FontFamily.Serif,
            fontWeight = FontWeight.Medium,
            fontSize = 24.sp,
            textAlign = TextAlign.Center,
        )

        Text(
            text = stringResource(R.string.lesson_coming_soon_body),
            modifier = Modifier.padding(horizontal = 32.dp),
            color = VintageColors.inkSoft,
            fontSize = 14.sp,
            lineHeight = 21.sp,
            textAlign = TextAlign.Center,
        )
    }
}

// ---- Body ----

@Composable
private fun DetailBody(
    lesson: Lesson,
    access: LessonAccess,
    showStatusLine: Boolean = true,
    horizontalPadding: Dp = 24.dp,
    showExtras: Boolean = true,
    showFunFact: Boolean = true,
) {
    val context = LocalContext.current

    val description = lesson.description.ifBlank {
        context.getString(R.string.lesson_default_description, lesson.subtitle)
    }
    val tips = lesson.practiceTips.ifEmpty {
        listOf(
            context.getString(R.string.lesson_default_tip_1),
            context.getString(R.string.lesson_default_tip_2),
        )
    }

    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = horizontalPadding)
            .padding(bottom = 32.dp)
    ) {
        if (showStatusLine) StatusLine(lesson, access)

        Text(
            text = lesson.title,
            // In two-pane the status line sits under the video, so the title leads.
            modifier = Modifier.padding(top = if (showStatusLine) 6.dp else 20.dp),
            color = VintageColors.inkDark,
            fontFamily = FontFamily.Serif,
            fontWeight = FontWeight.Medium,
            fontSize = 28.sp,
            lineHeight = 34.sp,
        )
        Text(
            text = lesson.subtitle,
            modifier = Modifier.padding(top = 2.dp),
            color = VintageColors.inkMuted,
            fontFamily = FontFamily.Serif,
            fontStyle = FontStyle.Italic,
            fontSize = 16.sp,
        )

        BrushDivider(Modifier.padding(vertical = 16.dp).width(120.dp))

        Text(
            text = description,
            color = VintageColors.inkSoft,
            fontSize = 14.sp,
            lineHeight = 22.sp,
        )

        if (showExtras && access.isPlayable) {
            lesson.extraVideos.forEach { ExtraVideoCard(it, Modifier.padding(top = 20.dp)) }
        }

        if (lesson.whatYoullLearn.isNotEmpty()) {
            NumberedCard(
                marker = "✦",
                markerColor = VintageColors.sageDark,
                markerSize = 12.sp,
                title = stringResource(R.string.lesson_youll_learn),
                items = lesson.whatYoullLearn,
                serifNumbers = true,
                modifier = Modifier.padding(top = 20.dp),
            )
        }

        NumberedCard(
            marker = "✦",
            markerColor = VintageColors.sealRed,
            markerSize = 14.sp,
            title = stringResource(R.string.lesson_practice_tips),
            items = tips,
            serifNumbers = false,
            modifier = Modifier.padding(top = 20.dp),
        )

        if (showFunFact) {
            lesson.funFact?.let { fact ->
                FunFactCard(fact, Modifier.padding(top = 20.dp))
            }
        }
    }
}

@Composable
private fun ExtraVideoCard(
    extra: LessonExtraVideo,
    modifier: Modifier = Modifier,
    content: @Composable (LessonExtraVideo) -> Unit = { YouTubeLessonPlayer(it.videoId) },
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OverlineLabel("✦  ${extra.title} · ${extra.duration}")
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(10.dp))
                .background(Color.Black)
        ) {
            content(extra)
        }
        Text(
            text = extra.subtitle,
            color = VintageColors.inkMuted,
            fontFamily = FontFamily.Serif,
            fontStyle = FontStyle.Italic,
            fontSize = 13.sp,
        )
    }
}

@Composable
private fun StatusLine(lesson: Lesson, access: LessonAccess, topPadding: Dp = 20.dp) {
    Row(
        Modifier.padding(top = topPadding),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val accent = if (access.isPlayable) VintageColors.sageDark else VintageColors.inkMuted
        Text(
            text = stringResource(access.markedBadgeRes).uppercase(),
            modifier = Modifier
                .clip(RoundedCornerShape(50))
                .background(accent.copy(alpha = 0.12f))
                .padding(horizontal = 9.dp, vertical = 3.dp),
            color = accent,
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = 2.sp,
        )
        Text(
            text = lesson.duration,
            color = VintageColors.inkMuted,
            fontSize = 11.sp,
        )
    }
}

/** Paper card holding a numbered list — used for both "you'll learn" and practice tips. */
@Composable
private fun NumberedCard(
    marker: String,
    markerColor: Color,
    markerSize: androidx.compose.ui.unit.TextUnit,
    title: String,
    items: List<String>,
    serifNumbers: Boolean,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(VintageColors.paperWarm.copy(alpha = 0.6f))
            .border(
                width = 1.dp,
                color = VintageColors.inkMuted.copy(alpha = 0.16f),
                shape = RoundedCornerShape(10.dp),
            )
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(text = marker, color = markerColor, fontSize = markerSize)
            OverlineLabel(text = title)
        }

        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items.forEachIndexed { index, item ->
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        text = if (serifNumbers) "%02d".format(index + 1) else "${index + 1}",
                        modifier = if (serifNumbers) Modifier.width(22.dp) else Modifier,
                        color = VintageColors.sageDark,
                        fontFamily = if (serifNumbers) FontFamily.Serif else FontFamily.SansSerif,
                        fontWeight = if (serifNumbers) FontWeight.SemiBold else FontWeight.Bold,
                        fontSize = 13.sp,
                    )
                    Text(
                        text = item,
                        color = VintageColors.inkSoft,
                        fontSize = if (serifNumbers) 14.sp else 13.sp,
                        lineHeight = if (serifNumbers) 20.sp else 19.sp,
                    )
                }
            }
        }
    }
}

@Composable
private fun FunFactCard(fact: String, modifier: Modifier = Modifier) {
    Column(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(
                Brush.linearGradient(
                    listOf(
                        VintageColors.sageDark.copy(alpha = 0.08f),
                        VintageColors.paperWarm.copy(alpha = 0.3f),
                    )
                )
            )
            .border(
                width = 1.dp,
                color = VintageColors.sageDark.copy(alpha = 0.2f),
                shape = RoundedCornerShape(10.dp),
            )
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(text = "🎋", fontSize = 14.sp)
            OverlineLabel(text = stringResource(R.string.lesson_fun_fact))
        }
        Text(
            text = fact,
            color = VintageColors.inkSoft,
            fontFamily = FontFamily.Serif,
            fontStyle = FontStyle.Italic,
            fontSize = 16.sp,
            lineHeight = 24.sp,
        )
    }
}
