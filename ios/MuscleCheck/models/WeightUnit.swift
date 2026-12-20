//
//  WeightUnit.swift
//  MuscleCheck
//

import Foundation

/// User preference for weight display. Internally we ALWAYS store weights in kg.
/// Conversion happens at the display/input boundary in the UI.
enum WeightUnit: String, CaseIterable, Codable, Identifiable {
    case kg
    case lbs

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .kg: return "kg"
        case .lbs: return "lbs"
        }
    }

    /// Converts a value stored in kg to this unit for display.
    func displayValue(fromKg kg: Double) -> Double {
        switch self {
        case .kg: return kg
        case .lbs: return kg * 2.20462
        }
    }

    /// Converts a value entered in this unit back to kg for storage.
    func toKg(_ value: Double) -> Double {
        switch self {
        case .kg: return value
        case .lbs: return value / 2.20462
        }
    }

    /// A stored kg value as typed text in this unit: one decimal at most, and only when there
    /// is one ("40", "22.5" — "22,5" in comma locales). No unit label. Rounding happens here,
    /// on display, so a lbs value converted to kg and back still reads as what was typed.
    func displayNumber(fromKg kg: Double, locale: Locale = .current) -> String {
        displayValue(fromKg: kg).formatted(
            .number.precision(.fractionLength(0...1)).grouping(.never).locale(locale)
        )
    }

    /// "40 kg" / "22.5 kg" / "50 lbs".
    func format(kg: Double, locale: Locale = .current) -> String {
        displayNumber(fromKg: kg, locale: locale) + " " + displayLabel
    }

    /// Parses a typed weight in this unit, accepting comma or point, rounded to one decimal.
    /// Nil for empty, non-numeric or non-positive input.
    static func parse(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value > 0 else { return nil }
        return (value * 10).rounded() / 10
    }
}
