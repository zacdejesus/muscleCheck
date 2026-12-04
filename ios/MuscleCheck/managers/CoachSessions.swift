//
//  CoachSessions.swift
//  MuscleCheck
//
//  Where the AI Coach's model sessions come from. The app uses `.system`; tests build
//  sessions on a scripted model, so the real prompts, schemas, checks and fallback run
//  without Apple Intelligence.
//
//  It hands out sessions rather than models on purpose: a custom `LanguageModel` needs
//  iOS 27, while the on-device path has to run on iOS 26, and `LanguageModelSession`
//  exists on both.
//

import FoundationModels

@available(iOS 26, *)
struct CoachSessions: Sendable {

    /// A session on Private Cloud Compute. Throws a `CoachFallbackReason` when PCC
    /// shouldn't be tried, which hands the request to the on-device model. Called per
    /// request: availability and quota change during the day.
    var makeCloudSession: @Sendable (_ instructions: Instructions) throws -> LanguageModelSession

    /// A fresh on-device session (see `MuscleCheckAI` for why one per suggestion).
    var makeOnDeviceSession: @Sendable (_ instructions: Instructions) -> LanguageModelSession

    /// How long Private Cloud Compute gets before the on-device model takes over.
    var privateCloudTimeout: Duration

    /// The real models. PCC answered in 2.1–4.5 s in testing (on Wi-Fi, model and
    /// session created per request), so 6 s leaves headroom for worse networks. Worst
    /// case with the fallback is that plus the on-device time (~3 s).
    static let system = CoachSessions(
        makeCloudSession: { instructions in
            guard #available(iOS 27, *) else { throw CoachFallbackReason.unavailable }
            let model = PrivateCloudComputeLanguageModel()
            guard model.isAvailable else { throw CoachFallbackReason.unavailable }
            guard !model.quotaUsage.isLimitReached else { throw CoachFallbackReason.quota }
            return LanguageModelSession(model: model, instructions: instructions)
        },
        makeOnDeviceSession: { instructions in
            LanguageModelSession(instructions: instructions)
        },
        privateCloudTimeout: .seconds(6)
    )
}
