package com.example.kept.feature.app

import android.app.Activity
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.example.kept.core.review.ReviewPrompter
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.launch
import javax.inject.Inject

/** Runs the review ask after a moment is carried on from (#270); see [ReviewPrompter]. */
@HiltViewModel
class ReviewViewModel @Inject constructor(private val prompter: ReviewPrompter) : ViewModel() {
    fun ask(activity: Activity, moment: String?, overlayShowing: Boolean) {
        viewModelScope.launch { prompter.ask(activity, moment, overlayShowing) }
    }
}
