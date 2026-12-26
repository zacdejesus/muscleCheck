//
//  HistoryPDFRenderer.swift
//  MuscleCheck
//
//  Draws the History report into a vector PDF: each page is a SwiftUI view rendered
//  with ImageRenderer straight into a PDF context, so text stays selectable and the
//  file stays small.
//

import SwiftUI

@MainActor
enum HistoryPDFRenderer {

    enum RenderError: Error {
        case cannotCreateContext
    }

    /// Writes the PDF and returns its URL. The file goes to the temporary directory by
    /// default; the share sheet copies it wherever the user sends it.
    static func render(
        _ report: HistoryReport,
        generatedOn: Date = Date(),
        in directory: URL = FileManager.default.temporaryDirectory
    ) throws -> URL {
        let url = directory.appending(path: fileName(for: report))
        var mediaBox = CGRect(origin: .zero, size: HistoryReportLayout.pageSize)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
            throw RenderError.cannotCreateContext
        }

        let pages = HistoryReportLayout.pages(for: report)
        for (index, page) in pages.enumerated() {
            let renderer = ImageRenderer(content: HistoryReportPageView(
                report: report, page: page, number: index + 1, total: pages.count, generatedOn: generatedOn
            ))
            renderer.proposedSize = ProposedViewSize(HistoryReportLayout.pageSize)
            context.beginPDFPage(nil)
            renderer.render { _, draw in draw(context) }
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    /// `MuscleCheck-2026-11-23_2026-12-20.pdf`, in the user's time zone so the dates
    /// match the ones printed in the report.
    static func fileName(for report: HistoryReport) -> String {
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        return "MuscleCheck-\(report.firstDay.formatted(style))_\(report.lastDay.formatted(style)).pdf"
    }
}
