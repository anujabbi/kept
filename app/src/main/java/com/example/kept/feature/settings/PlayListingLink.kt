package com.example.kept.feature.settings

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.example.kept.core.domain.PlayListing

/**
 * "Rate KEPT" (#270): KEPT's listing in the Play Store app, or in a browser when nothing handles
 * `market://` (an emulator image without Play). A device with neither does nothing; never a crash.
 */
fun openPlayListing(context: Context) {
    fun view(uri: String) = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).apply {
        if (context !is android.app.Activity) addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    val market = view(PlayListing.MARKET)
    // QUERY_ALL_PACKAGES is already declared, so this sees the Play Store on Android 11+.
    val handled = runCatching { market.resolveActivity(context.packageManager) != null }.getOrDefault(false)
    val first = PlayListing.uri(handled)
    try {
        context.startActivity(view(first))
    } catch (_: ActivityNotFoundException) {
        if (first != PlayListing.WEB) runCatching { context.startActivity(view(PlayListing.WEB)) }
    } catch (_: SecurityException) {
        // A handler we may not start: leave Settings as it is.
    }
}
