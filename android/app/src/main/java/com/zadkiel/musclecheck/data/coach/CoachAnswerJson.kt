package com.zadkiel.musclecheck.data.coach

import com.zadkiel.musclecheck.domain.coach.CoachAnswer
import com.zadkiel.musclecheck.domain.coach.InvalidCoachAnswerException
import org.json.JSONException
import org.json.JSONObject

/**
 * Reads the coach's JSON answer. Text around the object is ignored, because the on-device
 * model may wrap it in a code fence. Anything malformed is an invalid answer.
 */
internal object CoachAnswerJson {

    fun parse(text: String): CoachAnswer = try {
        val start = text.indexOf('{')
        val end = text.lastIndexOf('}')
        if (start < 0 || end < start) throw InvalidCoachAnswerException("No JSON object in the answer")
        val root = JSONObject(text.substring(start, end + 1))
        val blocks = root.getJSONArray("blocks")
        CoachAnswer(
            blocks = (0 until blocks.length()).map { i ->
                val block = blocks.getJSONObject(i)
                val exercises = block.optJSONArray("exercises")
                CoachAnswer.Block(
                    groupIndex = block.getInt("groupIndex"),
                    groupName = block.optString("groupName"),
                    exercises = (0 until (exercises?.length() ?: 0)).map { exercises!!.getString(it) },
                )
            },
            focus = root.optString("focus"),
            rationale = root.optString("rationale"),
        )
    } catch (e: JSONException) {
        throw InvalidCoachAnswerException("Malformed JSON: ${e.message}")
    }
}
