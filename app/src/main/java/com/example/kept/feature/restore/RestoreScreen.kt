package com.example.kept.feature.restore

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.example.kept.core.domain.RestoreCopy
import com.example.kept.core.domain.RestoreFound
import com.example.kept.core.domain.SprigForm
import com.example.kept.core.domain.SprigPose
import com.example.kept.core.domain.StartScreen
import com.example.kept.core.ui.DaybreakColors
import com.example.kept.core.ui.DaybreakIcons
import com.example.kept.core.ui.DaybreakType
import com.example.kept.core.ui.Hill
import com.example.kept.core.ui.PrimaryButton
import com.example.kept.core.ui.RowGroup
import com.example.kept.core.ui.SecondaryButton
import com.example.kept.core.ui.Sky
import com.example.kept.core.ui.SkyScaffold
import com.example.kept.core.ui.fitLongestWord
import com.example.kept.core.ui.ruleAbove
import com.example.kept.core.ui.sprig.SprigView

private val D = DaybreakColors

/**
 * "Welcome back." (#319): shown before anything else when Android restored KEPT's data. A dawn sky
 * like the welcome with Sprig behind the hill, what came back, and a fixed footer with **Start
 * fresh** (primary) and **Restore what I had**. Back does nothing special: leaving the app asks
 * again next time, as nothing was chosen.
 */
@Composable
fun RestoreScreen(onChosen: (StartScreen) -> Unit, vm: RestoreViewModel = hiltViewModel()) {
    val found by vm.found.collectAsStateWithLifecycle()
    val chosen by vm.chosen.collectAsStateWithLifecycle()
    LaunchedEffect(chosen) { chosen?.let(onChosen) }
    RestoreContent(found, onStartFresh = vm::startFresh, onRestore = vm::restore)
}

@Composable
internal fun RestoreContent(found: RestoreFound?, onStartFresh: () -> Unit, onRestore: () -> Unit) {
    Column(Modifier.fillMaxSize().background(D.cream).testTag("restore")) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
            Sky()
            Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 16.dp)) {
                if (found != null) Found(found)
            }
        }
        Footer(onStartFresh, onRestore)
    }
}

/** The dawn band: "KEPT", the headline, the line, then Sprig rising behind the hill. */
@Composable
private fun Sky() {
    val density = LocalDensity.current
    var textPx by remember { mutableIntStateOf(0) }
    val textH = with(density) { textPx.toDp() }
    val top = with(density) { WindowInsets.statusBars.getTop(this).toDp() }
    val sprigTop = top + 40.dp + textH + 18.dp
    val sprig = 150.dp
    // The hill's crest cuts Sprig about two thirds of the way down, as on the welcome.
    val skyHeight = sprigTop + sprig * 0.62f + Hill.RISE
    SkyScaffold(
        sky = Sky.dawn,
        skyHeight = skyHeight,
        modifier = Modifier.fillMaxWidth().height(skyHeight),
        skyContent = {
            SprigView(
                SprigForm.BUD,
                SprigPose.IDLE,
                Modifier.align(Alignment.TopCenter).padding(top = sprigTop).size(sprig).testTag("restore_sprig"),
            )
            Header(
                Modifier.wrapContentHeight(Alignment.Top, unbounded = true)
                    .padding(top = top + 40.dp, start = 28.dp, end = 28.dp)
                    .onSizeChanged { textPx = it.height },
            )
        },
    )
}

@Composable
private fun Header(modifier: Modifier) {
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val width = maxWidth
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                RestoreCopy.LABEL,
                style = DaybreakType.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 0.04.em),
                color = D.ink,
            )
            Text(
                RestoreCopy.HEADLINE,
                Modifier.testTag("restore_headline"),
                style = fitLongestWord(RestoreCopy.HEADLINE, DaybreakType.display.copy(fontSize = 46.sp, lineHeight = 46.sp), width),
                color = D.ink,
            )
            Text(
                RestoreCopy.BODY,
                Modifier.padding(end = 12.dp),
                style = DaybreakType.body.copy(fontSize = 18.sp, lineHeight = (18 * 1.35).sp),
                color = D.ink,
            )
        }
    }
}

/** "We found": the habits by name, then the streak and any Sprigs. */
@Composable
private fun Found(found: RestoreFound) {
    RowGroup(RestoreCopy.FOUND, Modifier.testTag("restore_found")) {
        FoundRow(
            DaybreakIcons.Check,
            RestoreCopy.habits(found.habitNames.size),
            found.habitNames.joinToString(", ").ifEmpty { null },
            first = true,
        )
        FoundRow(DaybreakIcons.Flame, RestoreCopy.streak(found.streakDays), RestoreCopy.sprigs(found.sprigs), first = false)
    }
}

@Composable
private fun FoundRow(icon: ImageVector, title: String, line: String?, first: Boolean) {
    Row(
        Modifier.fillMaxWidth().ruleAbove(!first).heightIn(min = 64.dp).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(40.dp).clip(RoundedCornerShape(14.dp)).background(D.purpleTint), contentAlignment = Alignment.Center) {
            Icon(icon, null, Modifier.size(20.dp), tint = D.purple)
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = DaybreakType.rowTitle.copy(fontSize = 17.sp, lineHeight = (17 * 1.2).sp), color = D.ink)
            if (line != null) Text(line, style = DaybreakType.bodySmall.copy(lineHeight = (14 * 1.3).sp), color = D.muted)
        }
    }
}

/** Fixed under the scroll: Start fresh (ink), Restore what I had (outline), and what Start fresh costs. */
@Composable
private fun Footer(onStartFresh: () -> Unit, onRestore: () -> Unit) {
    Column(Modifier.fillMaxWidth().background(D.cream)) {
        HorizontalDivider(thickness = 1.5.dp, color = D.line)
        Column(
            Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.navigationBars)
                .padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            PrimaryButton(RestoreCopy.START_FRESH, onClick = onStartFresh, modifier = Modifier.testTag("restore_start_fresh"))
            SecondaryButton(RestoreCopy.RESTORE, onClick = onRestore, modifier = Modifier.testTag("restore_keep"))
            Text(RestoreCopy.NOTE, style = DaybreakType.bodySmall.copy(lineHeight = (14 * 1.3).sp), color = D.muted, textAlign = TextAlign.Center)
        }
    }
}
