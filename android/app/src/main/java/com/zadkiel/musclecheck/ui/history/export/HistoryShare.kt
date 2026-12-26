package com.zadkiel.musclecheck.ui.history.export

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.zadkiel.musclecheck.R
import com.zadkiel.musclecheck.analytics.AnalyticsEvent
import com.zadkiel.musclecheck.analytics.AnalyticsTracker
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

/** A written History PDF waiting to be handed to the system chooser. */
data class HistoryShareRequest(val uri: Uri, val rangeDays: Int)

/**
 * Opens the system chooser for [request]. The chooser reports the app the user picked to
 * [HistoryShareReceiver], which is what fires `history_exported`: closing the chooser
 * without picking anything sends nothing, like the completed check on iOS.
 */
fun Context.shareHistoryPdf(request: HistoryShareRequest) {
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "application/pdf"
        putExtra(Intent.EXTRA_STREAM, request.uri)
        clipData = ClipData.newRawUri(null, request.uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    val callback = PendingIntent.getBroadcast(
        this,
        0,
        Intent(this, HistoryShareReceiver::class.java).putExtra(HistoryShareReceiver.EXTRA_RANGE_DAYS, request.rangeDays),
        // Mutable: the system adds the chosen component to it.
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
    )
    startActivity(Intent.createChooser(send, getString(R.string.history_export_title), callback.intentSender))
}

@AndroidEntryPoint
class HistoryShareReceiver : BroadcastReceiver() {

    @Inject lateinit var analytics: AnalyticsTracker

    override fun onReceive(context: Context, intent: Intent) {
        val rangeDays = intent.getIntExtra(EXTRA_RANGE_DAYS, -1)
        if (rangeDays > 0) analytics.track(AnalyticsEvent.HistoryExported(rangeDays))
    }

    companion object {
        const val EXTRA_RANGE_DAYS = "range_days"
    }
}
