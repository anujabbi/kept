package com.example.kept.feature.home

import android.app.Activity
import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.example.kept.core.data.HabitToday
import com.example.kept.core.data.prefs.Settings
import com.example.kept.core.domain.HomeCopy
import com.example.kept.core.domain.HomeLayout
import com.example.kept.core.domain.HomeSprig
import com.example.kept.core.domain.LeaveConfirm
import com.example.kept.core.domain.ProofType
import com.example.kept.core.domain.SprigLook
import com.example.kept.core.domain.minuteOfDayLabel
import com.example.kept.core.lock.RequiredPermissions
import com.example.kept.core.ui.AddFirstHabitRow
import com.example.kept.core.ui.DaybreakColors
import com.example.kept.core.ui.DaybreakHabitRow
import com.example.kept.core.ui.DaybreakType
import com.example.kept.core.ui.FIRST_LANDING_BODY
import com.example.kept.core.ui.FIRST_LANDING_BODY_NO_NOTIFICATIONS
import com.example.kept.core.ui.FirstLandingBanner
import com.example.kept.core.ui.fitLongestWord
import com.example.kept.core.ui.HabitRowState
import com.example.kept.core.ui.Hill
import com.example.kept.core.ui.LockOffBanner
import com.example.kept.core.ui.Motion
import com.example.kept.core.ui.SkyRamp
import com.example.kept.core.ui.SkyScaffold
import com.example.kept.core.ui.TooLateBanner
import com.example.kept.core.ui.keptTween
import com.example.kept.core.ui.rememberPhotoTick
import com.example.kept.core.ui.sprig.SprigView

/** What Home can ask for. Navigation is the caller's; Sprig is not a way to navigate. */
internal class HomeActions(
    val onComplete: (Long) -> Unit = {},
    val onUndo: (Long) -> Unit = {},
    val onPhoto: (Long, String) -> Unit = { _, _ -> },
    val onOpenPermissions: () -> Unit = {},
    val onOpenHabits: () -> Unit = {},
    val onFirstLandingSeen: () -> Unit = {},
    /** Logs today's session of a weekly goal; a second call the same day stores nothing. */
    val onWeeklyDone: (Long) -> Unit = {},
    val onWeeklyUndo: (Long) -> Unit = {},
    val onAddWeeklyGoal: () -> Unit = {},
    /** "Leave" in the "Leave KEPT?" dialog: closes the app (#273). */
    val onLeave: () -> Unit = {},
)

@Composable
fun HomeScreen(
    onOpenRecap: (String) -> Unit,
    onOpenReveal: (Long) -> Unit,
    onOpenPermissions: () -> Unit,
    onOpenHabits: () -> Unit,
    onAddWeeklyGoal: () -> Unit,
    /** Home is the current destination (not under another page mid-transition). */
    current: Boolean = true,
    /** The full-screen celebration is showing over Home; its own Back goes first. */
    celebrating: Boolean = false,
    vm: HomeViewModel = hiltViewModel(),
) {
    val s by vm.state.collectAsStateWithLifecycle()

    // Surface a fresh evolution first, then a pending recap.
    LaunchedEffect(s.unseenUnlock?.id) { s.unseenUnlock?.let { onOpenReveal(it.id) } }
    LaunchedEffect(s.pendingRecapDate, s.unseenUnlock) {
        if (s.pendingRecapDate != null && s.unseenUnlock == null) vm.openPendingRecap(onOpenRecap)
    }

    // The first-landing banner lasts while Home stays on screen. Leaving Home, by navigating away
    // or the app going to the background, ends it; a rotation does not (issue #41).
    val owner = LocalLifecycleOwner.current
    val activity = LocalContext.current as? Activity
    DisposableEffect(owner, activity) {
        val obs = LifecycleEventObserver { _, e ->
            if (e == Lifecycle.Event.ON_STOP && activity?.isChangingConfigurations != true) vm.firstLandingSeen()
        }
        owner.lifecycle.addObserver(obs)
        onDispose { owner.lifecycle.removeObserver(obs) }
    }

    if (!s.loaded) return

    HomeContent(
        s,
        remember(vm, onOpenPermissions, onOpenHabits, onAddWeeklyGoal, activity) {
            HomeActions(
                onComplete = { vm.complete(it) },
                onUndo = { vm.undo(it) },
                onPhoto = { id, path -> vm.completeWithPhoto(id, path) },
                onOpenPermissions = onOpenPermissions,
                onOpenHabits = onOpenHabits,
                onFirstLandingSeen = { vm.firstLandingSeen() },
                onWeeklyDone = { vm.logWeekly(it) },
                onWeeklyUndo = { vm.undoWeekly(it) },
                onAddWeeklyGoal = onAddWeeklyGoal,
                onLeave = { activity?.finish() },
            )
        },
        current = current,
        celebrating = celebrating,
    )
}

/**
 * Home in Daybreak (spec, Home; #218): a compact sky that follows the progress ramp, the headline
 * on the left and Sprig rising over the hill on the right, then one scrolling page: banners, the
 * habits, the week's goals, the last seven days and the shield. Rows are roomy for 1 to 3 habits
 * and compact from 4 ([HomeLayout]).
 */
@Composable
internal fun HomeContent(
    s: HomeUiState,
    actions: HomeActions,
    modifier: Modifier = Modifier,
    current: Boolean = true,
    celebrating: Boolean = false,
) {
    // The sky and Sprig follow the habits and any must-do session still holding.
    val total = s.day.total
    val done = s.day.done
    val light = SkyRamp.homeTextIsLight(done, total)
    val ink by animateColorAsState(SkyRamp.textOn(light), keptTween(Motion.SKY_MS), label = "sky-ink")
    var shieldOpen by rememberSaveable { mutableStateOf(false) }
    BackHandler(enabled = shieldOpen) { shieldOpen = false }
    // Back on Home asks before the app closes (#273); off whenever something else owns Back.
    var leaveAsked by rememberSaveable { mutableStateOf(false) }
    BackHandler(enabled = LeaveConfirm.backAsks(current, shieldOpen, celebrating)) { leaveAsked = true }
    if (leaveAsked) LeaveKeptConfirm(onLeave = { leaveAsked = false; actions.onLeave() }, onStay = { leaveAsked = false })

    val density = LocalDensity.current
    val inset = with(density) { WindowInsets.statusBars.getTop(this).toDp() }
    // The headline block's height, measured; a taller block (large font) moves the hill down.
    var textHeightPx by remember { mutableIntStateOf(0) }
    val textBottom = TEXT_TOP + with(density) { textHeightPx.toDp() }.value.toInt()
    val crest = HomeSprig.homeCrestDp(textBottom)
    val skyHeight = inset + crest.dp + Hill.RISE

    val toggleShield = { shieldOpen = !shieldOpen }
    BoxWithConstraints(modifier.fillMaxSize()) {
        // Column and Sprig widths come from the real screen width, not the 390dp design.
        val widths = HomeSprig.homeWidths(maxWidth.value.toInt())
        val sprigTop by animateDpAsState(
            inset + HomeSprig.homeTopDp(crest, done, total).dp,
            keptTween(Motion.RISE_MS, Motion.RiseEasing),
            label = "sprig-top",
        )
        SkyScaffold(
            sky = SkyRamp.homeSky(done, total),
            skyHeight = skyHeight,
            lightContent = light,
            skyContent = {
                HomeSprigOnSky(s, sprigTop, widths.sprigDp.dp)
                // Where the hill's crest is, for tests; takes no space and draws nothing.
                Box(Modifier.offset(y = inset + crest.dp).size(0.dp).testTag("home_crest"))
                HeadlineBlock(
                    s, ink, widths.textDp.dp,
                    Modifier.wrapContentHeight(Alignment.Top, unbounded = true).padding(top = inset + TEXT_TOP.dp)
                        .onSizeChanged { textHeightPx = it.height },
                )
            },
        ) {
            // The page starts 24dp above the sky's bottom edge, so the first row sits about 28dp
            // under the crest, clear of the hill's curve at the sides.
            HomePage(s, actions, shieldOpen, toggleShield, Modifier.liftBy(24.dp))
        }
        if (shieldOpen) {
            // Tapping anywhere, the button included, closes the card. Not in the semantics tree:
            // TalkBack closes it with the button.
            Box(Modifier.fillMaxSize().testTag("home_shield_scrim").pointerInput(Unit) { detectTapGestures { shieldOpen = false } })
        }
    }
}

/**
 * Draws this [lift] higher and [lift] taller, so it starts above its slot but still ends at the
 * slot's bottom (an `offset` would leave [lift] of the slot empty at the bottom).
 */
private fun Modifier.liftBy(lift: Dp): Modifier = layout { m, c ->
    val px = lift.roundToPx()
    val maxH = if (c.hasBoundedHeight) c.maxHeight + px else c.maxHeight
    val p = m.measure(c.copy(minHeight = minOf(c.minHeight + px, maxH), maxHeight = maxH))
    layout(p.width, (p.height - px).coerceAtLeast(0)) { p.place(0, -px) }
}

private const val TEXT_TOP = 16

@Composable
private fun BoxScope.HomeSprigOnSky(s: HomeUiState, top: Dp, size: Dp) {
    // Only a day finished before the give-up time is worth cheering about (issue #7), and not
    // while a weekly goal's must-do session is still holding the lock (story #175).
    val pose = SprigLook.pose(wilted = s.sprig.wilted, allDone = s.day.keptOnTime)
    // Tapping hops (SprigView handles it); it opens nothing.
    SprigView(
        s.form, pose,
        Modifier.align(Alignment.TopEnd).padding(end = HomeSprig.COMPACT_SPRIG_END_DP.dp).offset(y = top).size(size).testTag("home_sprig"),
        wilted = s.sprig.wilted,
    )
}

/** The streak pill, then the headline (38/38) and its line, on the left beside Sprig. */
@Composable
private fun HeadlineBlock(s: HomeUiState, ink: Color, textWidth: Dp, modifier: Modifier = Modifier) {
    val total = s.day.total
    val done = s.day.done
    val headline = HomeCopy.headline(total, done, s.day.keptOnTime)
    val giveUp = (s.lock?.settings ?: Settings()).dueMinute.minuteOfDayLabel()
    val line = HomeCopy.line(total, done, giveUp, s.pastDue, s.lock?.breakActiveUntil != null, s.day.weeklyMissed)
    val headStyle = fitLongestWord(headline, DaybreakType.headline.copy(fontSize = 38.sp, lineHeight = 38.sp), textWidth)
    Column(modifier.fillMaxWidth().padding(horizontal = 24.dp)) {
        StreakPill(s.sprig.streakDays, ink)
        Spacer(Modifier.height(6.dp))
        Column(Modifier.width(textWidth)) {
            Text(headline, Modifier.testTag("home_headline"), style = headStyle, color = ink)
            Spacer(Modifier.height(8.dp))
            Text(line, Modifier.testTag("home_line"), style = DaybreakType.body.copy(lineHeight = 20.sp), color = ink)
        }
    }
}

/** Banners, in the spec's order, when they apply. */
@Composable
private fun ColumnScope.Banners(s: HomeUiState, actions: HomeActions) {
    if (s.missingLockPermissions.isNotEmpty()) {
        LockOffBanner(RequiredPermissions.lockOffBody(s.missingLockPermissions), onFix = actions.onOpenPermissions, Modifier.testTag("home_lock_off"))
    }
    if (s.firstLanding) {
        FirstLandingBanner(
            onGotIt = actions.onFirstLandingSeen,
            modifier = Modifier.testTag("home_first_landing"),
            body = if (s.notificationsGranted) FIRST_LANDING_BODY else FIRST_LANDING_BODY_NO_NOTIFICATIONS,
        )
    }
    if (showTooLate(s)) TooLateBanner(Modifier.testTag("home_too_late"))
}

internal fun showTooLate(s: HomeUiState): Boolean = s.pastDue && s.today.total > 0 && !s.today.allDoneOnTime

private fun anyBanner(s: HomeUiState) = s.missingLockPermissions.isNotEmpty() || s.firstLanding || showTooLate(s)

@Composable
private fun TodayHeader(s: HomeUiState, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.Bottom) {
        Text("Today", style = DaybreakType.section, color = DaybreakColors.ink)
        if (s.today.total > 0) {
            Text(HomeCopy.count(s.today.done, s.today.total), style = DaybreakType.bodySmall, fontWeight = FontWeight.SemiBold, color = DaybreakColors.muted, maxLines = 1)
        }
    }
}

@Composable
private fun Week(s: HomeUiState, shieldOpen: Boolean, onToggleShield: () -> Unit) {
    WeekSection(
        // Today is gold once the whole promise is kept: the habits and, on a must-do day, the session (story #176).
        s.lastSeven.map { (d, r) -> d to dayDot(d == s.date, r, s.day.keptOnTime) },
        s.sprig.bestStreak,
    )
    // The shield button's touch area is 48dp around a 28dp visual, so 10dp of the 12dp gap is inside it.
    Spacer(Modifier.height(2.dp))
    ShieldButton(ready = s.sprig.shieldAvailable, open = shieldOpen, onToggle = onToggleShield)
}

/**
 * Everything below the hill scrolls together (#218): banners, "Today" and the habits, the weekly
 * goal cards, then "Last 7 days" and the shield, which are no longer pinned. With no goal, the
 * "Add a weekly goal" row comes last instead, so an invitation does not push the week further down.
 */
@Composable
private fun HomePage(s: HomeUiState, actions: HomeActions, shieldOpen: Boolean, onToggleShield: () -> Unit, modifier: Modifier = Modifier) {
    val roomy = HomeLayout.forHabitCount(s.today.total) == HomeLayout.ROOMY
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp).testTag("home_page"),
        verticalArrangement = Arrangement.spacedBy(if (roomy) 10.dp else 8.dp),
    ) {
        if (anyBanner(s)) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { Banners(s, actions) }
        TodayHeader(s, Modifier.padding(horizontal = 4.dp))
        if (s.today.total == 0) AddFirstHabitRow(actions.onOpenHabits, Modifier.testTag("home_add_first"))
        s.today.habits.forEach { HomeHabitRow(it, roomy, actions) }
        val hasGoals = s.weeklyGoals.isNotEmpty()
        if (hasGoals) WeeklySection(s.weeklyGoals, actions, Modifier.padding(top = 8.dp), lockEndedToday = s.pastDue)
        Column(Modifier.padding(start = 4.dp, end = 4.dp, top = 14.dp, bottom = if (hasGoals) 20.dp else 0.dp).testTag("home_week")) {
            Week(s, shieldOpen, onToggleShield)
        }
        if (!hasGoals) WeeklySection(s.weeklyGoals, actions, Modifier.padding(top = 4.dp, bottom = 20.dp))
    }
}

/**
 * A habit on Home: [DaybreakHabitRow] plus the camera for photo habits ([rememberPhotoTick]).
 * The tick haptic for a photo habit plays once the photo is saved, not on the tap that opens the
 * camera.
 */
@Composable
private fun HomeHabitRow(h: HabitToday, roomy: Boolean, actions: HomeActions) {
    val snap = rememberPhotoTick { path -> actions.onPhoto(h.id, path) }
    val photo = h.habit.proofType == ProofType.PHOTO
    DaybreakHabitRow(
        title = h.habit.title,
        detail = HomeCopy.habitDetail(h.habit.targetValue, h.habit.unit),
        state = when {
            !h.isDone -> HabitRowState.ToDo
            h.late -> HabitRowState.DoneLate
            else -> HabitRowState.Done
        },
        onTick = { if (photo) snap() else actions.onComplete(h.id) },
        onUndo = { actions.onUndo(h.id) },
        modifier = Modifier.testTag("home_habit_${h.id}"),
        photo = photo,
        roomy = roomy,
    )
}
