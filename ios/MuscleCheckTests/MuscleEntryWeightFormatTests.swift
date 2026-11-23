//
//  MuscleEntryWeightFormatTests.swift
//  MuscleCheckTests
//
//  Covers `formattedLastWeight`: one decimal at most, shown only when there is one.
//  Serialized because it reads the shared `weightUnit` preference. The decimal
//  separator follows the device locale, so expectations build it from `Locale.current`.
//

import Testing
@testable import MuscleCheck
import Foundation

@Suite(.serialized)
struct MuscleEntryWeightFormatTests {

    /// "72.5" or "72,5", depending on the locale the tests run in.
    private func dec(_ whole: Int, _ tenth: Int) -> String {
        "\(whole)\(Locale.current.decimalSeparator ?? ".")\(tenth)"
    }

    private func entry(weightKg: Double?) -> MuscleEntry {
        let e = MuscleEntry(name: "Pecho")
        if let w = weightKg { e.addSession(Date(), weight: w) }
        return e
    }

    @Test
    func testWholeNumberKg() {
        UserDefaultsManager.shared.weightUnit = .kg
        #expect(entry(weightKg: 60).formattedLastWeight == "60 kg")
    }

    @Test
    func testKeepsOneDecimalKg() {
        UserDefaultsManager.shared.weightUnit = .kg
        #expect(entry(weightKg: 72.5).formattedLastWeight == dec(72, 5) + " kg")
    }

    @Test
    func testRoundsToOneDecimalKg() {
        UserDefaultsManager.shared.weightUnit = .kg
        #expect(entry(weightKg: 72.46).formattedLastWeight == dec(72, 5) + " kg")
        #expect(entry(weightKg: 72.04).formattedLastWeight == "72 kg")
    }

    @Test
    func testConvertsAndRoundsLbs() {
        UserDefaultsManager.shared.weightUnit = .lbs
        // 20 kg → 44.09 lbs → "44.1 lbs"
        #expect(entry(weightKg: 20).formattedLastWeight == dec(44, 1) + " lbs")
    }

    @Test
    func testNilWhenNoWeight() {
        UserDefaultsManager.shared.weightUnit = .kg
        #expect(entry(weightKg: nil).formattedLastWeight == nil)
    }
}
