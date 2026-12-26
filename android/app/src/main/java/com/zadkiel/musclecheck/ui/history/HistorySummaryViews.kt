package com.zadkiel.musclecheck.ui.history

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.EventAvailable
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.zadkiel.musclecheck.R
import com.zadkiel.musclecheck.domain.MuscleFrequency
import java.util.Locale

/** The raised card History draws its blocks on. */
@Composable
fun Modifier.historyCard(): Modifier =
    background(MaterialTheme.colorScheme.surface, RoundedCornerShape(12.dp)).padding(16.dp)

/** Total days trained and the 8-week average, side by side. */
@Composable
fun HistorySummaryCards(totalDays: Int, averagePerWeek: Double, modifier: Modifier = Modifier) {
    Row(modifier = modifier, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        SummaryCard(
            title = stringResource(R.string.stats_total_days),
            value = "$totalDays",
            icon = Icons.Filled.EventAvailable,
            modifier = Modifier.weight(1f),
        )
        SummaryCard(
            title = stringResource(R.string.stats_avg_per_week),
            spokenTitle = stringResource(R.string.history_avg_per_week_a11y),
            value = String.format(Locale.getDefault(), "%.1f", averagePerWeek),
            icon = Icons.Filled.BarChart,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun SummaryCard(
    title: String,
    value: String,
    icon: ImageVector,
    modifier: Modifier = Modifier,
    /** Read aloud instead of [title] when the short visible label reads badly. */
    spokenTitle: String = title,
) {
    Column(
        modifier = modifier
            .historyCard()
            .clearAndSetSemantics { contentDescription = "$spokenTitle: $value" },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(14.dp))
            Text(title, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Text(
            text = value,
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.primary,
        )
    }
}

/**
 * "What you train most": unique training days per group, all time, sorted descending.
 * Name and value stay in text ink; the bar alone carries the brand hue.
 */
@Composable
fun MuscleFrequencyChart(data: List<MuscleFrequency>, modifier: Modifier = Modifier) {
    val maxCount = (data.maxOfOrNull { it.count } ?: 1).coerceAtLeast(1)
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(
            text = stringResource(R.string.history_most_trained_title),
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.semantics { heading() },
        )
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            data.forEach { item ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = item.muscle,
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.width(96.dp),
                    )
                    Box(Modifier.weight(1f).height(14.dp), contentAlignment = Alignment.CenterStart) {
                        Box(
                            Modifier
                                .fillMaxWidth(item.count.toFloat() / maxCount)
                                .height(14.dp)
                                .background(MaterialTheme.colorScheme.primary, RoundedCornerShape(topEnd = 4.dp, bottomEnd = 4.dp)),
                        )
                    }
                    Text(
                        text = "${item.count}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.width(24.dp),
                        textAlign = TextAlign.End,
                    )
                }
            }
        }
    }
}
