//
//  SentenceCasedTests.swift
//  MuscleCheckTests
//

import Testing
import Foundation
@testable import MuscleCheck

@Suite("Sentence-cased dates")
struct SentenceCasedTests {

    @Test(arguments: [
        ("es", "diciembre de 2026", "Diciembre de 2026"),
        ("es", "sábado, 26 de diciembre", "Sábado, 26 de diciembre"),
        ("fr", "décembre 2026", "Décembre 2026"),
        ("it", "dicembre 2026", "Dicembre 2026"),
        ("en", "December 2026", "December 2026"),
        ("es", "", ""),
    ])
    func onlyTheFirstLetterChanges(language: String, date: String, expected: String) {
        #expect(date.sentenceCased(locale: Locale(identifier: language)) == expected)
    }
}
