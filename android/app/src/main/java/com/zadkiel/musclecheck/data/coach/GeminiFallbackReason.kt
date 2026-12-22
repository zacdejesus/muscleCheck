package com.zadkiel.musclecheck.data.coach

import com.google.firebase.FirebaseNetworkException
import com.google.firebase.ai.type.APINotConfiguredException
import com.google.firebase.ai.type.ContentBlockedException
import com.google.firebase.ai.type.PromptBlockedException
import com.google.firebase.ai.type.QuotaExceededException
import com.google.firebase.ai.type.RequestTimeoutException
import com.google.firebase.ai.type.ResponseStoppedException
import com.google.firebase.ai.type.SerializationException
import com.google.firebase.ai.type.ServerException
import com.google.firebase.ai.type.ServiceDisabledException
import com.zadkiel.musclecheck.domain.coach.CoachFallbackReason
import com.zadkiel.musclecheck.domain.coach.InvalidCoachAnswerException
import java.io.IOException

/** Maps a failed Gemini request to the reason sent to analytics. */
internal fun geminiFallbackReason(error: Throwable): CoachFallbackReason = when {
    // The SDK wraps connection errors, so look at the causes too.
    generateSequence(error) { it.cause }.take(5)
        .any { it is IOException || it is FirebaseNetworkException } -> CoachFallbackReason.NETWORK
    else -> when (error) {
        is QuotaExceededException -> CoachFallbackReason.QUOTA
        is RequestTimeoutException -> CoachFallbackReason.TIMEOUT
        is ServiceDisabledException, is APINotConfiguredException -> CoachFallbackReason.UNAVAILABLE
        is ServerException -> CoachFallbackReason.SERVICE
        is PromptBlockedException, is ContentBlockedException -> CoachFallbackReason.REJECTED
        is InvalidCoachAnswerException, is SerializationException, is ResponseStoppedException ->
            CoachFallbackReason.INVALID
        else -> CoachFallbackReason.OTHER
    }
}
