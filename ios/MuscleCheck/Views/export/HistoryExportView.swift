//
//  HistoryExportView.swift
//  MuscleCheck
//
//  Pro: pick a range of days, get a PDF of History for it, share it. The gate lives
//  in the caller (ContentView), so this sheet assumes Pro.
//

import SwiftUI
import UIKit

struct HistoryExportView: View {
    let entries: [MuscleEntry]
    var analytics: any AnalyticsTracking = AnalyticsService.shared
    var now: () -> Date = Date.init

    @Environment(\.dismiss) private var dismiss
    @State private var from: Date
    @State private var through: Date
    @State private var exported: ExportedFile?
    @State private var showsError = false

    private struct ExportedFile: Identifiable {
        let url: URL
        let rangeDays: Int
        var id: URL { url }
    }

    /// The quick ranges above the date pickers. `.allTime` starts on the first day
    /// anything was logged.
    enum Preset: CaseIterable {
        case lastFourWeeks, lastThreeMonths, lastYear, allTime

        var titleKey: LocalizedStringKey {
            switch self {
            case .lastFourWeeks: "history_export_preset_4_weeks"
            case .lastThreeMonths: "history_export_preset_3_months"
            case .lastYear: "history_export_preset_12_months"
            case .allTime: "history_export_preset_all_time"
            }
        }

        func range(entries: [MuscleEntry], now: Date) -> (from: Date, through: Date) {
            let calendar = Date.appCalendar
            let today = calendar.startOfDay(for: now)
            let start: Date? = switch self {
            case .lastFourWeeks: calendar.date(byAdding: .day, value: -27, to: today)
            case .lastThreeMonths: calendar.date(byAdding: .month, value: -3, to: today)
            case .lastYear: calendar.date(byAdding: .year, value: -1, to: today)
            case .allTime: HistoryReport.firstTrainingDay(in: entries)
            }
            return (min(start ?? today, today), today)
        }
    }

    init(entries: [MuscleEntry], analytics: any AnalyticsTracking = AnalyticsService.shared,
         now: @escaping () -> Date = Date.init) {
        self.entries = entries
        self.analytics = analytics
        self.now = now
        let range = HistoryReport.defaultRange(now: now())
        _from = State(initialValue: range.from)
        _through = State(initialValue: range.through)
    }

    var body: some View {
        let today = Date.appCalendar.startOfDay(for: now())
        let report = HistoryReport(entries: entries, from: from, through: through)
        NavigationStack {
            Form {
                Section {
                    ForEach(Preset.allCases, id: \.self) { preset in
                        let range = preset.range(entries: entries, now: now())
                        Button {
                            from = range.from
                            through = range.through
                        } label: {
                            HStack {
                                Text(preset.titleKey).foregroundStyle(.primary)
                                Spacer()
                                if isSameDay(range.from, from) && isSameDay(range.through, through) {
                                    Image(systemName: "checkmark").foregroundStyle(Color.brand)
                                }
                            }
                        }
                    }
                }

                Section {
                    DatePicker("history_export_from", selection: $from, in: ...through, displayedComponents: .date)
                    DatePicker("history_export_to", selection: $through, in: from...max(from, today),
                               displayedComponents: .date)
                } footer: {
                    Text("history_export_summary \(report.daysTrained) \(report.weekCount)")
                }

                Section {
                    Button {
                        export(report)
                    } label: {
                        Label("history_export_create", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity)
                            .fontWeight(.semibold)
                    }
                }
            }
            .navigationTitle("history_export_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("cancel") { dismiss() }
                }
            }
            .sheet(item: $exported) { file in
                ShareSheet(items: [file.url]) { completed in
                    guard completed else { return }
                    analytics.track(.historyExported(rangeDays: file.rangeDays))
                    dismiss()
                }
                .presentationDetents([.medium, .large])
            }
            .alert("history_export_failed", isPresented: $showsError) {}
        }
    }

    private func export(_ report: HistoryReport) {
        do {
            let url = try HistoryPDFRenderer.render(report, generatedOn: now())
            exported = ExportedFile(url: url, rangeDays: report.dayCount)
        } catch {
            CrashDiagnostics.record(error, operation: "history_pdf_export")
            showsError = true
        }
    }

    private func isSameDay(_ a: Date, _ b: Date) -> Bool {
        Date.appCalendar.isDate(a, inSameDayAs: b)
    }
}

/// The system share sheet, wrapped so the caller learns whether the user actually sent
/// the file somewhere (ShareLink doesn't report it).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onComplete: (_ completed: Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in onComplete(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
