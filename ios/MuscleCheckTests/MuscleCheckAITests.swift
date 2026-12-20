//
//  MuscleCheckAITests.swift
//  MuscleCheckTests
//
//  The coach's engine choice and fallback, run on Assay's FakeModel through
//  `CoachSessions`: real sessions, prompts and @Generable schemas, scripted answers.
//  The test target runs on iOS 27, so the PCC path is always tried first.
//

import Assay
import FoundationModels
import Testing
@testable import MuscleCheck

@Suite("MuscleCheckAI engine and fallback")
@MainActor
struct MuscleCheckAITests {

    private let groups = [MuscleEntry(name: "Chest", category: "gym"),
                          MuscleEntry(name: "Back", category: "gym"),
                          MuscleEntry(name: "Legs", category: "gym")]

    private static let cloudAnswer = """
        {"blocks": [
            {"groupIndex": 0, "groupName": "Chest", "exercises": ["Bench press", "Push-up", "Fly"]},
            {"groupIndex": 1, "groupName": "Back", "exercises": ["Row", "Pull-up", "Lat pulldown"]}
         ],
         "focus": "Chest and back",
         "rationale": "You haven't trained either this week."}
        """

    // Same schema as PCC since #60. `groupsForToday` keeps all three groups here (no day
    // has two of them), so the indices refer to this suite's `groups`.
    private static let onDeviceAnswer = """
        {"blocks": [
            {"groupIndex": 2, "groupName": "Legs", "exercises": ["Squat", "Lunge", "Leg press"]},
            {"groupIndex": 1, "groupName": "Back", "exercises": ["Row", "Pull-up", "Lat pulldown"]}
         ],
         "focus": "Legs and back",
         "rationale": "A balanced day."}
        """

    /// Sessions backed by the two fakes. `cloudGate` stands in for PCC's availability
    /// and quota checks.
    private func sessions(
        cloud: FakeModel,
        onDevice: FakeModel,
        cloudGate: CoachFallbackReason? = nil,
        timeout: Duration = .seconds(5)
    ) -> CoachSessions {
        CoachSessions(
            makeCloudSession: { instructions in
                if let cloudGate { throw cloudGate }
                return LanguageModelSession(model: cloud, instructions: instructions)
            },
            makeOnDeviceSession: { instructions in
                LanguageModelSession(model: onDevice, instructions: instructions)
            },
            privateCloudTimeout: timeout
        )
    }

    @Test("PCC answers: its suggestion is used and on-device is never asked")
    func privateCloudAnswers() async throws {
        let cloud = FakeModel(.json(Self.cloudAnswer))
        let onDevice = FakeModel()
        let coach = MuscleCheckAI(sessions: sessions(cloud: cloud, onDevice: onDevice))
        var partials = 0

        let result = try await coach.suggestWorkout(eligible: groups) { _ in partials += 1 }

        #expect(result.engine == .privateCloud)
        #expect(result.fallbackReason == nil)
        #expect(result.suggestion.blocks.map(\.groupName) == ["Chest", "Back"])
        #expect(partials == 0, "PCC answers whole; only on-device streams")
        #expect(onDevice.calls.isEmpty)
    }

    @Test("PCC can't be tried: on-device answers and the reason is kept",
          arguments: [CoachFallbackReason.unavailable, .quota])
    func privateCloudGated(reason: CoachFallbackReason) async throws {
        let cloud = FakeModel()
        let onDevice = FakeModel(.json(Self.onDeviceAnswer))
        let coach = MuscleCheckAI(sessions: sessions(cloud: cloud, onDevice: onDevice, cloudGate: reason))

        let result = try await coach.suggestWorkout(eligible: groups)

        #expect(result.engine == .onDevice)
        #expect(result.fallbackReason == reason)
        #expect(result.suggestion.blocks.map(\.groupName) == ["Legs", "Back"])
        #expect(cloud.calls.isEmpty)
    }

    @Test("A PCC block whose copied name disagrees with its index sends it to on-device")
    func echoedNameMismatchFallsBack() async throws {
        let mismatched = Self.cloudAnswer.replacingOccurrences(
            of: #""groupName": "Back""#, with: #""groupName": "Legs""#
        )
        let cloud = FakeModel(.json(mismatched))
        let onDevice = FakeModel(.json(Self.onDeviceAnswer))
        let coach = MuscleCheckAI(sessions: sessions(cloud: cloud, onDevice: onDevice))

        let result = try await coach.suggestWorkout(eligible: groups)

        #expect(result.engine == .onDevice)
        #expect(result.fallbackReason == .invalid)
        #expect(cloud.calls.count == 1)
    }

    @Test("PCC slower than the deadline: on-device answers with reason timeout")
    func privateCloudTimesOut() async throws {
        let cloud = FakeModel(.json(Self.cloudAnswer).delayed(by: .seconds(2)))
        let onDevice = FakeModel(.json(Self.onDeviceAnswer))
        let coach = MuscleCheckAI(sessions: sessions(
            cloud: cloud, onDevice: onDevice, timeout: .milliseconds(50)
        ))

        let result = try await coach.suggestWorkout(eligible: groups)

        #expect(result.engine == .onDevice)
        #expect(result.fallbackReason == .timeout)
    }

    @Test("On-device streams snapshots and returns the final one")
    func onDeviceStreams() async throws {
        let chunks = stride(from: 0, to: Self.onDeviceAnswer.count, by: 20).map { start in
            let from = Self.onDeviceAnswer.index(Self.onDeviceAnswer.startIndex, offsetBy: start)
            let to = Self.onDeviceAnswer.index(from, offsetBy: 20, limitedBy: Self.onDeviceAnswer.endIndex)
                ?? Self.onDeviceAnswer.endIndex
            return String(Self.onDeviceAnswer[from..<to])
        }
        let onDevice = FakeModel(.chunks(chunks), capabilities: .init([.guidedGeneration]))
        let coach = MuscleCheckAI(sessions: sessions(
            cloud: FakeModel(), onDevice: onDevice, cloudGate: .unavailable
        ))
        var partials: [RoutineSuggestion] = []

        let result = try await coach.suggestWorkout(eligible: groups) { partials.append($0) }

        #expect(!partials.isEmpty)
        #expect(partials.last == result.suggestion)
        #expect(result.suggestion.focus == "Legs and back")
    }

    @Test("On-device answer with no valid group throws noValidBlocks")
    func onDeviceWithoutValidGroupsThrows() async throws {
        let outOfRange = Self.onDeviceAnswer
            .replacingOccurrences(of: #""groupIndex": 2"#, with: #""groupIndex": 7"#)
            .replacingOccurrences(of: #""groupIndex": 1"#, with: #""groupIndex": 9"#)
        let coach = MuscleCheckAI(sessions: sessions(
            cloud: FakeModel(), onDevice: FakeModel(.json(outOfRange)), cloudGate: .unavailable
        ))

        await #expect(throws: RoutineSuggestionError.self) {
            _ = try await coach.suggestWorkout(eligible: groups)
        }
    }

    @Test("On-device answer left with one valid group throws noValidBlocks")
    func onDeviceWithOneValidGroupThrows() async throws {
        // The second block's copied name disagrees with its index, so it's dropped and
        // "Legs and back" would show over a single block.
        let oneValid = Self.onDeviceAnswer
            .replacingOccurrences(of: #""groupName": "Back""#, with: #""groupName": "Chest""#)
        let coach = MuscleCheckAI(sessions: sessions(
            cloud: FakeModel(), onDevice: FakeModel(.json(oneValid)), cloudGate: .unavailable
        ))

        await #expect(throws: RoutineSuggestionError.self) {
            _ = try await coach.suggestWorkout(eligible: groups)
        }
    }
}
