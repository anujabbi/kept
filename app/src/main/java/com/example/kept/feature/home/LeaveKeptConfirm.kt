package com.example.kept.feature.home

import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.example.kept.core.domain.LeaveConfirm
import com.example.kept.core.ui.DaybreakType
import com.example.kept.core.ui.DaybreakColors as D

/**
 * "Leave KEPT?" (#273): the settings confirm's cream card, like Settings' `SignOutConfirm`.
 * Nothing is lost by leaving, so "Leave" is purple; "Stay", Back or a tap outside keeps Home.
 */
@Composable
internal fun LeaveKeptConfirm(onLeave: () -> Unit, onStay: () -> Unit) {
    AlertDialog(
        onDismissRequest = onStay,
        title = { Text(LeaveConfirm.TITLE, style = DaybreakType.section, color = D.ink) },
        text = { Text(LeaveConfirm.BODY, Modifier.testTag("leave_body"), style = DaybreakType.body, color = D.muted) },
        confirmButton = {
            TextButton(onClick = onLeave, Modifier.heightIn(min = 48.dp).testTag("leave_confirm")) {
                Text(LeaveConfirm.LEAVE, style = DaybreakType.button, fontWeight = FontWeight.Bold, color = D.purple)
            }
        },
        dismissButton = {
            TextButton(onClick = onStay, Modifier.heightIn(min = 48.dp).testTag("leave_stay")) {
                Text(LeaveConfirm.STAY, style = DaybreakType.button, color = D.ink)
            }
        },
        containerColor = D.cream,
    )
}
