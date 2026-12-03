//
//  AssayDogfoodTests.swift
//  MuscleCheckTests
//
//  Uses Assay (https://github.com/zacdejesus/Assay) in this test target. The app still
//  deploys to iOS 18 and never imports Assay; only MuscleCheckTests targets iOS 27, which
//  is Assay's minimum. FakeModel backs a real LanguageModelSession, so these run in the
//  simulator and in CI without Apple Intelligence.
//

import Assay
import FoundationModels
import Testing
@testable import MuscleCheck

@Suite("Assay dogfood")
@MainActor
struct AssayDogfoodTests {

    @Test("FakeModel answers inside the app's hosted test bundle")
    func fakeModelRunsInHostedTests() async throws {
        let model = FakeModel("Push day")
        let session = LanguageModelSession(model: model)

        let response = try await session.respond(to: "Suggest a day")

        #expect(response.content == "Push day")
        #expect(model.calls.count == 1)
        #expect(model.calls[0].prompt == "Suggest a day")
    }

    @Test("The coach's PCC prompt and schema decode a scripted answer")
    func cloudCoachSchemaDecodes() async throws {
        let groups = [MuscleEntry(name: "Chest", category: "gym"),
                      MuscleEntry(name: "Back", category: "gym"),
                      MuscleEntry(name: "Legs", category: "gym")]
        let model = FakeModel(.json("""
            {"blocks": [
                {"groupIndex": 0, "groupName": "Chest", "exercises": ["Bench press", "Push-up", "Fly"]},
                {"groupIndex": 1, "groupName": "Back", "exercises": ["Row", "Pull-up", "Lat pulldown"]}
             ],
             "focus": "Chest and back",
             "rationale": "You haven't trained either this week."}
            """))
        let session = LanguageModelSession(model: model, instructions: LocalizedStrings.cloudCoachInstructions)

        let prompt = LocalizedStrings.cloudCoachPrompt(history: CoachHistory.lines(for: groups))
        let answer = try await session.respond(to: prompt, generating: CloudWorkoutSuggestion.self).content

        #expect(answer.blocks.map(\.groupIndex) == [0, 1])
        #expect(answer.focus == "Chest and back")
        let call = try #require(model.calls.first)
        #expect(call.expectsStructuredOutput)
        for name in ["0=Chest", "1=Back", "2=Legs"] {
            #expect(call.prompt?.contains(name) == true, "Prompt lacks \(name)")
        }
    }
}
