//
//  WeightUnitTests.swift
//  MuscleCheckTests
//

import Testing
@testable import MuscleCheck
import Foundation

struct WeightUnitTests {

    // MARK: - displayValue(fromKg:)

    @Test
    func testKgDisplayIsIdentity() {
        #expect(WeightUnit.kg.displayValue(fromKg: 80.0) == 80.0)
        #expect(WeightUnit.kg.displayValue(fromKg: 0) == 0)
    }

    @Test
    func testLbsDisplayMultipliesByConversionFactor() {
        let kg = 100.0
        let lbs = WeightUnit.lbs.displayValue(fromKg: kg)
        // 100 kg ≈ 220.462 lbs
        #expect(abs(lbs - 220.462) < 0.001)
    }

    // MARK: - toKg

    @Test
    func testToKgFromKgIsIdentity() {
        #expect(WeightUnit.kg.toKg(80.0) == 80.0)
    }

    @Test
    func testToKgFromLbsDividesByConversionFactor() {
        let lbs = 220.462
        let kg = WeightUnit.lbs.toKg(lbs)
        #expect(abs(kg - 100.0) < 0.001)
    }

    // MARK: - round-trip

    @Test
    func testRoundTripKgPreservesValue() {
        for value in [0.5, 1.0, 60.0, 80.5, 100.0, 250.0] {
            let lbs = WeightUnit.lbs.displayValue(fromKg: value)
            let backToKg = WeightUnit.lbs.toKg(lbs)
            #expect(abs(backToKg - value) < 0.0001, "Round-trip failed for \(value)")
        }
    }

    // MARK: - decimals (parse + display)

    @Test
    func parseAcceptsCommaOrPointAndRoundsToOneDecimal() {
        #expect(WeightUnit.parse("22.5") == 22.5)
        #expect(WeightUnit.parse("22,5") == 22.5)
        #expect(WeightUnit.parse("40") == 40)
        #expect(WeightUnit.parse("22.46") == 22.5)
        #expect(WeightUnit.parse("") == nil)
        #expect(WeightUnit.parse("0") == nil)
        #expect(WeightUnit.parse("abc") == nil)
    }

    @Test
    func displayShowsADecimalOnlyWhenThereIsOne() {
        let en = Locale(identifier: "en_US"), es = Locale(identifier: "es_ES")
        #expect(WeightUnit.kg.format(kg: 40, locale: en) == "40 kg")
        #expect(WeightUnit.kg.format(kg: 22.5, locale: en) == "22.5 kg")
        #expect(WeightUnit.kg.displayNumber(fromKg: 22.5, locale: es) == "22,5")
        #expect(WeightUnit.kg.displayNumber(fromKg: 1500, locale: en) == "1500")
    }

    @Test
    func lbsTypedValueReadsBackUnchanged() {
        let en = Locale(identifier: "en_US")
        for typed in [50.0, 45.5, 135.0] {
            let stored = WeightUnit.lbs.toKg(typed)
            #expect(WeightUnit.lbs.displayNumber(fromKg: stored, locale: en)
                    == typed.formatted(.number.precision(.fractionLength(0...1)).locale(en)))
        }
    }

    // MARK: - display label

    @Test
    func testDisplayLabel() {
        #expect(WeightUnit.kg.displayLabel == "kg")
        #expect(WeightUnit.lbs.displayLabel == "lbs")
    }

    // MARK: - rawValue / Codable

    @Test
    func testRawValueRoundTrip() {
        #expect(WeightUnit(rawValue: "kg") == .kg)
        #expect(WeightUnit(rawValue: "lbs") == .lbs)
        #expect(WeightUnit(rawValue: "invalid") == nil)
    }

    @Test
    func testAllCasesIsTwo() {
        #expect(WeightUnit.allCases.count == 2)
    }
}
