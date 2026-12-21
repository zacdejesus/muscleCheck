package com.zadkiel.musclecheck.ui.history.export

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.FileProvider
import androidx.core.graphics.withTranslation
import com.zadkiel.musclecheck.R
import com.zadkiel.musclecheck.domain.HistoryReport
import com.zadkiel.musclecheck.domain.HistoryReportPage
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import javax.inject.Inject

/**
 * Draws the History report into a PDF with [PdfDocument], one Canvas per page. Same layout
 * as the iOS report: an overview with the range totals and "What you train most", then the
 * week table over as many pages as it needs. Page units are points (1/72 in), US Letter.
 */
class HistoryPdfWriter @Inject constructor(
    @ApplicationContext private val context: Context,
) {

    /** Writes the PDF to the app's cache and returns a content URI other apps can read. */
    fun write(report: HistoryReport, generatedOn: LocalDate = LocalDate.now()): Uri {
        val directory = File(context.cacheDir, EXPORT_DIR).apply { mkdirs() }
        val file = File(directory, fileName(report))
        val pages = HistoryReportPage.pagesFor(report)
        val document = PdfDocument()
        try {
            pages.forEachIndexed { index, page ->
                val info = PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, index + 1).create()
                val pdfPage = document.startPage(info)
                PageDrawer(pdfPage.canvas, report, page, index + 1, pages.size, generatedOn).draw()
                document.finishPage(pdfPage)
            }
            file.outputStream().use { document.writeTo(it) }
        } finally {
            document.close()
        }
        return FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
    }

    private inner class PageDrawer(
        private val canvas: Canvas,
        private val report: HistoryReport,
        private val page: HistoryReportPage,
        private val number: Int,
        private val total: Int,
        private val generatedOn: LocalDate,
    ) {
        private val left = MARGIN
        private val right = PAGE_WIDTH - MARGIN
        private var y = MARGIN

        fun draw() {
            header()
            when (page) {
                HistoryReportPage.Overview -> overview()
                is HistoryReportPage.Weeks -> weekTable(page.range)
            }
            footer()
        }

        private fun header() {
            y += text("MuscleCheck", left, y, size = 11f, bold = true, color = BRAND)
            y += 4f
            y += text(context.getString(R.string.report_title), left, y,
                size = if (page == HistoryReportPage.Overview) 24f else 16f, bold = true)
            y += 4f
            y += text(rangeText(report), left, y, size = 12f, color = SECONDARY)
            y += 24f
        }

        private fun footer() {
            val baseline = PAGE_HEIGHT - MARGIN
            val date = generatedOn.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG))
            text(context.getString(R.string.report_generated, date), left, baseline - 9f, size = 9f, color = SECONDARY)
            val pageText = context.getString(R.string.report_page, number, total)
            val paint = paint(9f, color = SECONDARY)
            text(pageText, right - paint.measureText(pageText), baseline - 9f, size = 9f, color = SECONDARY)
        }

        // MARK: Overview

        private fun overview() {
            val gap = 12f
            val boxWidth = (right - left - 2 * gap) / 3
            val boxHeight = 62f
            val numbers = NumberFormat.getNumberInstance().apply { maximumFractionDigits = 1; minimumFractionDigits = 1 }
            listOf(
                R.string.report_days_trained to report.daysTrained.toString(),
                R.string.report_weeks to report.weekCount.toString(),
                R.string.stats_avg_per_week to numbers.format(report.averageDaysPerWeek),
            ).forEachIndexed { i, (title, value) ->
                val x = left + i * (boxWidth + gap)
                box(x, y, boxWidth, boxHeight)
                text(context.getString(title), x + 12f, y + 12f, size = 10f, color = SECONDARY)
                text(value, x + 12f, y + 28f, size = 22f, bold = true, color = BRAND)
            }
            y += boxHeight + 24f

            if (!report.hasTrainingData) {
                text(context.getString(R.string.report_no_training), left, y, size = 13f, color = SECONDARY)
                return
            }

            val bars = report.muscleFrequency.take(HistoryReportPage.MAX_CHART_BARS)
            val rowHeight = 28f
            val boxTop = y
            val chartHeight = 12f + 20f + 12f + bars.size * rowHeight + 4f
            box(left, boxTop, right - left, chartHeight)
            y += 12f
            y += text(context.getString(R.string.history_most_trained_title), left + 12f, y, size = 14f, bold = true)
            y += 12f
            val max = bars.maxOf { it.count }.coerceAtLeast(1)
            val labelWidth = 110f
            val barLeft = left + 12f + labelWidth
            val barMaxWidth = right - 12f - 30f - barLeft
            for (bar in bars) {
                text(bar.muscle, left + 12f, y + 6f, size = 10f, maxWidth = labelWidth - 8f)
                val width = barMaxWidth * bar.count / max
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = BRAND }
                canvas.drawRoundRect(RectF(barLeft, y + 6f, barLeft + width, y + 18f), 3f, 3f, paint)
                text(bar.count.toString(), barLeft + width + 6f, y + 6f, size = 9f, color = SECONDARY)
                y += rowHeight
            }
        }

        // MARK: Week table

        private fun weekTable(range: IntRange) {
            y += text(context.getString(R.string.report_weekly_title), left, y, size = 14f, bold = true)
            y += 10f
            val weekWidth = 110f
            val daysRight = left + weekWidth + 40f
            val groupsLeft = daysRight + 12f
            text(context.getString(R.string.report_column_week), left, y, size = 10f, bold = true, color = SECONDARY)
            val daysHeader = context.getString(R.string.report_column_days)
            text(daysHeader, daysRight - paint(10f, bold = true).measureText(daysHeader), y, size = 10f, bold = true, color = SECONDARY)
            text(context.getString(R.string.report_column_groups), groupsLeft, y, size = 10f, bold = true, color = SECONDARY)
            y += 18f
            divider()
            val dateFormat = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
            for (week in report.weeks.subList(range.first, range.last + 1)) {
                val rowTop = y + 9f
                text(week.start.format(dateFormat), left, rowTop, size = 11f)
                val days = week.daysTrained.toString()
                text(days, daysRight - paint(11f, bold = true).measureText(days), rowTop, size = 11f, bold = true,
                    color = if (week.daysTrained > 0) BRAND else SECONDARY)
                val groups = if (week.groups.isEmpty()) "—" else week.groups.joinToString(", ")
                val height = text(groups, groupsLeft, rowTop, size = 11f, maxWidth = right - groupsLeft, maxLines = 2)
                y = maxOf(y + 30f, rowTop + height + 9f)
                divider()
            }
        }

        // MARK: Primitives

        private fun divider() {
            val paint = Paint().apply { color = DIVIDER; strokeWidth = 0.5f }
            canvas.drawLine(left, y, right, y, paint)
        }

        /** A thin outlined box: shadows and tinted fills print poorly. */
        private fun box(x: Float, top: Float, width: Float, height: Float) {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; color = DIVIDER; strokeWidth = 1f }
            canvas.drawRoundRect(RectF(x, top, x + width, top + height), 8f, 8f, paint)
        }

        /** Draws [value] with its top at [top]; returns the height it took. */
        private fun text(
            value: String,
            x: Float,
            top: Float,
            size: Float,
            bold: Boolean = false,
            color: Int = INK,
            maxWidth: Float = right - x,
            maxLines: Int = 1,
        ): Float {
            val layout = StaticLayout.Builder
                .obtain(value, 0, value.length, paint(size, bold, color), maxWidth.toInt().coerceAtLeast(1))
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setMaxLines(maxLines)
                .setEllipsize(TextUtils.TruncateAt.END)
                .setIncludePad(false)
                .build()
            canvas.withTranslation(x, top) { layout.draw(this) }
            return layout.height.toFloat()
        }

        private fun paint(size: Float, bold: Boolean = false, color: Int = INK) =
            TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = size
                this.color = color
                typeface = Typeface.create(Typeface.DEFAULT, if (bold) Typeface.BOLD else Typeface.NORMAL)
            }
    }

    companion object {
        const val PAGE_WIDTH = 612
        const val PAGE_HEIGHT = 792
        private const val MARGIN = 40f
        private const val EXPORT_DIR = "exports"
        private const val BRAND = 0xFF0EA5E9.toInt()
        private const val INK = 0xFF000000.toInt()
        private const val SECONDARY = 0xFF6B7280.toInt()
        private const val DIVIDER = 0x1F000000

        fun rangeText(report: HistoryReport): String {
            val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
            return "${report.firstDay.format(format)} – ${report.lastDay.format(format)}"
        }

        /** `MuscleCheck-2026-11-23_2026-12-20.pdf`. */
        fun fileName(report: HistoryReport): String = "MuscleCheck-${report.firstDay}_${report.lastDay}.pdf"
    }
}
