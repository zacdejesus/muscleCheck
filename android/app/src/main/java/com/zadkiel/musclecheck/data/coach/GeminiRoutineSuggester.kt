package com.zadkiel.musclecheck.data.coach

import com.google.firebase.Firebase
import com.google.firebase.ai.ai
import com.google.firebase.ai.type.GenerativeBackend
import com.google.firebase.ai.type.RequestOptions
import com.google.firebase.ai.type.Schema
import com.google.firebase.ai.type.content
import com.google.firebase.ai.type.generationConfig
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.remoteconfig.FirebaseRemoteConfig
import com.google.firebase.remoteconfig.remoteConfigSettings
import com.zadkiel.musclecheck.domain.coach.CoachHistory
import com.zadkiel.musclecheck.domain.coach.CoachModel
import com.zadkiel.musclecheck.domain.coach.CoachPrompts
import com.zadkiel.musclecheck.domain.coach.InvalidCoachAnswerException
import com.zadkiel.musclecheck.domain.coach.RoutineSuggestion
import com.zadkiel.musclecheck.domain.coach.resolve
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeoutOrNull
import javax.inject.Inject
import javax.inject.Singleton

/**
 * The coach's cloud model: Gemini, through Firebase AI Logic on the Vertex AI (Agent Platform) backend.
 *
 * - No API key in the app: the Firebase proxy signs the call. Every request carries an App
 *   Check token (Play Integrity in release, the debug provider in debug builds; see
 *   `AppCheckProviders`), and AI Logic rejects requests without one.
 * - Each install signs in anonymously, so the per-user quota set in the console applies.
 * - [LOCATION] pins processing to the EU; on Vertex, prompts aren't used for training.
 * - The model name comes from Remote Config (`coach_model`), so it can change without a
 *   release; [DEFAULT_MODEL] covers the first launch and a failed fetch.
 */
@Singleton
class GeminiRoutineSuggester @Inject constructor() : CoachModel {

    private val remoteConfig: FirebaseRemoteConfig by lazy {
        FirebaseRemoteConfig.getInstance().apply {
            setConfigSettingsAsync(
                remoteConfigSettings { minimumFetchIntervalInSeconds = FETCH_INTERVAL_SECONDS },
            )
            setDefaultsAsync(mapOf(MODEL_KEY to DEFAULT_MODEL))
        }
    }

    private val ai by lazy { Firebase.ai(backend = GenerativeBackend.vertexAI(LOCATION)) }

    override suspend fun suggest(eligible: List<MuscleEntry>, language: String): RoutineSuggestion {
        signInIfNeeded()
        val model = ai.generativeModel(
            modelName = modelName(),
            generationConfig = generationConfig {
                responseMimeType = "application/json"
                responseSchema = RESPONSE_SCHEMA
                temperature = 0.7f
                maxOutputTokens = 512
            },
            systemInstruction = content { text(CoachPrompts.instructions(language)) },
            requestOptions = RequestOptions(timeoutInMillis = TIMEOUT_MILLIS),
        )

        val prompt = CoachPrompts.prompt(CoachHistory.lines(eligible), language)
        val text = model.generateContent(prompt).text
            ?: throw InvalidCoachAnswerException("Empty response")
        return CoachAnswerJson.parse(text).resolve(eligible)
    }

    /** One anonymous user per install; Firebase keeps it signed in across launches. */
    private suspend fun signInIfNeeded() {
        val auth = FirebaseAuth.getInstance()
        if (auth.currentUser == null) auth.signInAnonymously().await()
    }

    /** Fetches at most once per [FETCH_INTERVAL_SECONDS]; never waits long for it. */
    private suspend fun modelName(): String {
        withTimeoutOrNull(CONFIG_TIMEOUT_MILLIS) {
            runCatching { remoteConfig.fetchAndActivate().await() }
        }
        return remoteConfig.getString(MODEL_KEY).ifBlank { DEFAULT_MODEL }
    }

    companion object {
        /** EU multi-region: [DEFAULT_MODEL] isn't served in single regions like europe-west1. */
        const val LOCATION = "eu"
        const val MODEL_KEY = "coach_model"
        const val DEFAULT_MODEL = "gemini-3.5-flash-lite"
        private const val TIMEOUT_MILLIS = 20_000L
        private const val CONFIG_TIMEOUT_MILLIS = 2_000L
        private const val FETCH_INTERVAL_SECONDS = 12 * 60 * 60L

        /**
         * Same fields as the iOS `CloudWorkoutSuggestion`. Each block copies its group's name
         * next to the index, which [resolve] checks: with custom names the model otherwise
         * wrote leg exercises under "Upper body".
         */
        private val RESPONSE_SCHEMA = Schema.obj(
            properties = mapOf(
                "blocks" to Schema.array(
                    items = Schema.obj(
                        properties = mapOf(
                            "groupIndex" to Schema.integer(
                                "Index of the chosen muscle group, from the numbered list provided",
                            ),
                            "groupName" to Schema.string(
                                "The chosen group's name, copied exactly as it appears in the list",
                            ),
                            "exercises" to Schema.array(
                                items = Schema.string(),
                                description = "Three exercises that train exactly what this group's name says",
                                minItems = 3,
                                maxItems = 3,
                            ),
                        ),
                    ),
                    description = "Exactly 2 muscle groups that are coherent to train together today",
                    minItems = 2,
                    maxItems = 2,
                ),
                "focus" to Schema.string("Short label for the day that describes the two chosen groups"),
                "rationale" to Schema.string(
                    "One short sentence to the user, in second person, on why this day given their history",
                ),
            ),
        )
    }
}
