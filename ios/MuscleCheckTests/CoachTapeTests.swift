//
//  CoachTapeTests.swift
//  MuscleCheckTests
//
//  What Private Cloud Compute really answers to the coach, recorded with Assay and replayed
//  here. MuscleCheckAITests covers our code with scripted answers; these tapes cover the model,
//  which Apple can change on its servers without an app or OS update.
//
//  The requests are the coach's own prompt, instructions and schema, with one difference:
//  greedy sampling instead of the app's random one, so asking again is comparable.
//
//  Replay needs nothing and runs in CI. Recording and the drift check call the real model, so
//  they need a simulator on a Mac with Apple Intelligence, in English, and a signed build:
//
//    TEST_RUNNER_ASSAY_CASSETTE=record xcodebuild test … -only-testing:MuscleCheckTests/CoachTapeTests
//    TEST_RUNNER_COACH_DRIFT=1         xcodebuild test … -only-testing:MuscleCheckTests/CoachTapeTests
//

import Assay
import Foundation
import FoundationModels
import Testing
@testable import MuscleCheck

@Suite("Coach on recorded Private Cloud Compute answers",
       .enabled(if: (LocalizedStrings.appLanguage ?? "en") == "en", "The tapes hold the English prompts"))
@MainActor
struct CoachTapeTests {

    /// A user's eligible groups, as days since each session.
    struct Scenario: Sendable, CustomTestStringConvertible {
        let tape: String
        let groups: [(name: String, daysAgo: [Int])]
        var testDescription: String { tape }
    }

    nonisolated static let scenarios = [
        // Three coherent days on offer; the history points at pull.
        Scenario(tape: "coach-cloud-least-trained", groups: [
            ("Chest", [3, 7, 10]), ("Shoulders", [3, 10]), ("Back", [20]), ("Biceps", []),
            ("Legs", [2, 6, 9]), ("Abs", [2, 9])
        ]),
        // One coherent pair among groups that don't go together.
        Scenario(tape: "coach-cloud-one-pair", groups: [
            ("Chest", []), ("Back", [4, 8]), ("Legs", [15]), ("Biceps", [4])
        ]),
        // A new user: no history to choose with.
        Scenario(tape: "coach-cloud-no-history", groups: [
            ("Chest", []), ("Back", []), ("Legs", []), ("Triceps", []), ("Abs", [])
        ]),
        // Names the user typed, which the model has to copy and write exercises for.
        Scenario(tape: "coach-cloud-custom-names", groups: [
            ("Upper body", [5]), ("Legs", [3]), ("Glutes & hamstrings", [12]), ("Calves", [])
        ])
    ]

    private static let environment = ProcessInfo.processInfo.environment

    @Test("The recorded answer is a day the coach would show", arguments: scenarios)
    func recordedAnswerPasses(scenario: Scenario) async throws {
        // Never `.auto`: with a tape missing it would record, and without the entitlement
        // (CI builds are unsigned) Private Cloud Compute traps instead of throwing.
        let cassette = try Cassette(
            scenario.tape,
            mode: Self.environment["ASSAY_CASSETTE"] == "record" ? .record : .replay,
            recording: PrivateCloudComputeLanguageModel()
        )
        let today = Date()
        let entries = scenario.groups.map { group in
            let entry = MuscleEntry(name: group.name, category: ActivityCategory.gym.rawValue)
            for day in group.daysAgo {
                if let date = Date.appCalendar.date(byAdding: .day, value: -day, to: today) {
                    entry.addSession(date)
                }
            }
            return entry
        }
        let session = LanguageModelSession(model: cassette.model, instructions: LocalizedStrings.cloudCoachInstructions)

        let answer = try await session.respond(
            to: LocalizedStrings.cloudCoachPrompt(history: CoachHistory.lines(for: entries, today: today)),
            generating: CloudWorkoutSuggestion.self,
            options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 512)
        ).content

        #expect(CoachCriterion.problems(answer, offered: scenario.groups.map(\.name)) == [])
    }

    /// Asks Private Cloud Compute the tapes' requests again. A reworded answer is reported as
    /// changed; only one that breaks the coach's promise fails.
    @Test("Private Cloud Compute still answers as well as the tapes",
          .enabled(if: environment["COACH_DRIFT"] == "1", "Calls the real model: set COACH_DRIFT=1"))
    func drift() async throws {
        let tapes = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("__Cassettes__")
        var reports: [DriftReport] = []
        for scenario in Self.scenarios {
            reports.append(try await Drift.check(
                tape: tapes.appendingPathComponent("\(scenario.tape).json"),
                on: PrivateCloudComputeLanguageModel(),
                passes: CoachCriterion.passes
            ))
        }
        let report = DriftReport.merged(reports)
        print(report.markdown())
        #expect(report.count(.flippedToFail) == 0, "\(report.markdown())")
    }
}

/// What the coach promises, read back from a request and an answer.
private enum CoachCriterion {

    static let passes: Drift.Check = { request, answer in
        guard let content = try? GeneratedContent(json: answer),
              let suggestion = try? CloudWorkoutSuggestion(content) else { return false }
        return problems(suggestion, offered: offered(in: request.prompt)).isEmpty
    }

    /// What is wrong with a suggestion, in words; empty when the coach would show it. The app
    /// itself checks the first three; a pair from two training days would reach the user.
    static func problems(_ suggestion: CloudWorkoutSuggestion, offered: [String]) -> [String] {
        var problems: [String] = []
        let blocks = suggestion.blocks
        if blocks.count != 2 || Set(blocks.map(\.groupIndex)).count != 2 {
            problems.append("not two different groups: \(blocks.map(\.groupIndex))")
        }
        for block in blocks {
            if !WorkoutEligibility.echoedNameMatches(block.groupName, index: block.groupIndex, eligibleNames: offered) {
                problems.append("index \(block.groupIndex) doesn't match the name \(block.groupName)")
            }
            if block.exercises.count != 3 {
                problems.append("\(block.groupName) has \(block.exercises.count) exercises")
            }
        }
        // Custom names have no training day, so only groups the app can place are compared.
        let days = Set(blocks.compactMap { TargetMuscle.single(inName: $0.groupName)?.trainingDay })
        if days.count > 1 {
            problems.append("\(blocks.map(\.groupName)) aren't trained on the same day")
        }
        return problems
    }

    /// The names in the prompt's list, whose lines read "0=Back: 4 days ago; 2".
    private static func offered(in prompt: String) -> [String] {
        prompt.split(separator: "\n").compactMap { line in
            line.firstMatch(of: /^\d+=(.+): [^:]*; \d+$/).map { String($0.1) }
        }
    }
}
