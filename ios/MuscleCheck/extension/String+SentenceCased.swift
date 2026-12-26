//
//  String+SentenceCased.swift
//  MuscleCheck
//

import Foundation

extension String {
    /// First letter uppercased, the rest untouched. For dates used as titles: `capitalized`
    /// uppercases every word, which gives "Diciembre De 2026" in Spanish.
    func sentenceCased(locale: Locale = .current) -> String {
        prefix(1).uppercased(with: locale) + dropFirst()
    }
}
