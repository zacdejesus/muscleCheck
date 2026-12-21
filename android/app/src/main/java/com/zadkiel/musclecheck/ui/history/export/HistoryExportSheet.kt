package com.zadkiel.musclecheck.ui.history.export

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DateRangePicker
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDateRangePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.zadkiel.musclecheck.R
import com.zadkiel.musclecheck.domain.HistoryReport
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/** The quick ranges above "Custom range". [ALL_TIME] starts on the first day anything was logged. */
enum class ExportPreset(val titleRes: Int) {
    LAST_4_WEEKS(R.string.history_export_preset_4_weeks),
    LAST_3_MONTHS(R.string.history_export_preset_3_months),
    LAST_12_MONTHS(R.string.history_export_preset_12_months),
    ALL_TIME(R.string.history_export_preset_all_time);

    fun range(entries: List<MuscleEntry>, today: LocalDate): ClosedRange<LocalDate> {
        val start = when (this) {
            LAST_4_WEEKS -> today.minusDays(27)
            LAST_3_MONTHS -> today.minusMonths(3)
            LAST_12_MONTHS -> today.minusYears(1)
            ALL_TIME -> HistoryReport.firstTrainingDay(entries) ?: today
        }
        return minOf(start, today)..today
    }
}

/**
 * Pro: pick a range of days and create the History PDF for it. The gate lives in the
 * caller, so this sheet assumes Pro. [onCreate] writes the PDF; the screen shares it.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HistoryExportSheet(
    entries: List<MuscleEntry>,
    isWorking: Boolean,
    onCreate: (from: LocalDate, through: LocalDate) -> Unit,
    onDismiss: () -> Unit,
    today: LocalDate = LocalDate.now(),
) {
    var range by remember { mutableStateOf(HistoryReport.defaultRange(today)) }
    var showsPicker by remember { mutableStateOf(false) }
    val report = remember(entries, range) { HistoryReport(entries, range.start, range.endInclusive) }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.padding(horizontal = 24.dp).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.history_export_title), style = MaterialTheme.typography.titleLarge)
            Column(Modifier.padding(vertical = 8.dp)) {
                ExportPreset.entries.forEach { preset ->
                    val presetRange = preset.range(entries, today)
                    OptionRow(stringResource(preset.titleRes), selected = presetRange == range) { range = presetRange }
                }
                OptionRow(stringResource(R.string.history_export_custom), selected = false) { showsPicker = true }
            }
            HorizontalDivider()
            Text(
                text = HistoryPdfWriter.rangeText(report),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.padding(top = 12.dp),
            )
            Text(
                text = stringResource(R.string.history_export_summary, report.daysTrained, report.weekCount),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Button(
                onClick = { onCreate(range.start, range.endInclusive) },
                enabled = !isWorking,
                modifier = Modifier.fillMaxWidth().padding(top = 16.dp),
            ) {
                if (isWorking) {
                    CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                } else {
                    Text(stringResource(R.string.history_export_create), fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }

    if (showsPicker) {
        val todayMillis = today.toUtcMillis()
        val state = rememberDateRangePickerState(
            initialSelectedStartDateMillis = range.start.toUtcMillis(),
            initialSelectedEndDateMillis = range.endInclusive.toUtcMillis(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis <= todayMillis
            },
        )
        DatePickerDialog(
            onDismissRequest = { showsPicker = false },
            confirmButton = {
                TextButton(
                    enabled = state.selectedStartDateMillis != null,
                    onClick = {
                        val start = state.selectedStartDateMillis?.toLocalDate()
                        if (start != null) range = start..(state.selectedEndDateMillis?.toLocalDate() ?: start)
                        showsPicker = false
                    },
                ) { Text(stringResource(android.R.string.ok)) }
            },
            dismissButton = {
                TextButton(onClick = { showsPicker = false }) { Text(stringResource(android.R.string.cancel)) }
            },
        ) {
            DateRangePicker(state = state, modifier = Modifier.weight(1f))
        }
    }
}

@Composable
private fun OptionRow(title: String, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        if (selected) Icon(Icons.Filled.Check, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
    }
}

/** The date picker works in UTC midnights. */
private fun LocalDate.toUtcMillis(): Long = atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()

private fun Long.toLocalDate(): LocalDate = Instant.ofEpochMilli(this).atZone(ZoneOffset.UTC).toLocalDate()
