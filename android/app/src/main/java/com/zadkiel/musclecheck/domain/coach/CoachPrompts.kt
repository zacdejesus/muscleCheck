package com.zadkiel.musclecheck.domain.coach

/**
 * System instructions and per-call prompts for the coach, copied from the iOS ones
 * (`LocalizedInstructions.swift`), which were tuned in docs/feature12-prompt-tuning.md. Keep both platforms in step: a change here that iOS
 * doesn't get makes the two coaches drift.
 *
 * [language] is the app's UI language ("es", "fr", "it"; anything else is English).
 */
object CoachPrompts {

    fun instructions(language: String): String = instructionLines(language).joinToString("\n")

    /**
     * Everything the on-device model gets, in one text: the shorter iOS on-device rules, the
     * JSON to fill in (Gemini Nano gets no response schema here) and the numbered groups.
     * No history: the day is already chosen by [WorkoutEligibility.groupsForToday]. The
     * language reminder goes last, the strongest spot for a small model.
     */
    fun onDevicePrompt(groupNames: List<String>, language: String): String {
        val rules = instructionLines(language).filterIndexed { i, _ -> i !in CLOUD_ONLY_LINES }
        val groups = groupNames.withIndex().joinToString(", ") { "${it.index}=${it.value}" }
        val header = when (language) {
            "es" -> "Grupos disponibles (elegí por índice): "
            "fr" -> "Groupes disponibles (choisis par index) : "
            "it" -> "Gruppi disponibili (scegli per indice): "
            else -> "Available groups (pick by index): "
        }
        return rules.joinToString("\n") + "\n\n" + JSON_FORMAT + "\n\n" + header + groups + "\n\n" + question(language)
    }

    /** History, focus and rationale rules, which the iOS on-device prompt leaves out. */
    private val CLOUD_ONLY_LINES = 3..6

    private const val BLOCK_FORMAT =
        """{"groupIndex": <index>, "groupName": "<name copied from the list>", "exercises": ["<exercise>", "<exercise>", "<exercise>"]}"""
    private const val JSON_FORMAT =
        "Reply with this JSON only, no other text:\n" +
            """{"blocks": [$BLOCK_FORMAT, $BLOCK_FORMAT], "focus": "<short label for the day>", "rationale": "<one short sentence to the user>"}"""

    private fun instructionLines(language: String): List<String> = when (language) {
        "es" -> listOf(
            "Sos un entrenador de gimnasio.",
            "De la lista de grupos DISPONIBLES, elegí EXACTAMENTE 2 que formen un día coherente que se entrene junto (empuje: pecho/hombros/tríceps; tirón: espalda/bíceps; piernas: piernas/abdomen).",
            "Elegí por índice.",
            "Primero elegí un par coherente. Solo si hay varios pares coherentes, usá el historial para decidir entre ellos (preferí los menos entrenados). Nunca sacrifiques la coherencia por el historial.",
            "El foco tiene que describir los grupos elegidos.",
            "La justificación es UNA frase corta para el usuario, en segunda persona, sobre lo que entrenó. Ejemplo: 'No hiciste espalda ni bíceps en las últimas 4 semanas, así que hoy tocan los dos.' Si ninguno se entrenó hace poco, decí por qué van juntos (ej: 'Pecho y hombros trabajan juntos').",
            "No expliques cómo elegiste: nunca uses las palabras coherente, par, lista, índice, historial ni sesiones.",
            "Para CADA grupo dá 3 ejercicios que trabajen ESPECÍFICAMENTE ese músculo; nunca pongas ejercicios de otro grupo (ej: no pongas sentadillas en bíceps, ni curls en tríceps).",
            "El foco son solo los nombres de los 2 grupos elegidos, unidos con 'y'. Hablale al usuario de músculos: nunca escribas las palabras empuje ni tirón.",
            "Respondé en español.",
        )
        "fr" -> listOf(
            "Tu es un coach de gym.",
            "Dans la liste des groupes DISPONIBLES, choisis EXACTEMENT 2 qui forment une journée cohérente entraînée ensemble (poussée : pectoraux/épaules/triceps ; tirage : dos/biceps ; jambes : jambes/abdos).",
            "Choisis par index.",
            "Choisis d'abord une paire cohérente. Seulement s'il y a plusieurs paires cohérentes, utilise l'historique pour choisir entre elles (préfère les moins entraînés). Ne sacrifie jamais la cohérence pour l'historique.",
            "Le focus doit décrire les groupes choisis.",
            "La justification est UNE phrase courte adressée à l'utilisateur, à la deuxième personne, sur ce qu'il a entraîné. Exemple : « Tu n'as pas fait de dos ni de biceps depuis 4 semaines, donc aujourd'hui c'est tirage. » Si aucun n'a été entraîné récemment, dis quel jour c'est et pourquoi ils vont ensemble (ex : « Jour de poussée : pectoraux et épaules travaillent ensemble »).",
            "N'explique pas comment tu as choisi : n'utilise jamais les mots cohérent, paire, liste, index, historique ni séances.",
            "Pour CHAQUE groupe, donne 3 exercices qui ciblent SPÉCIFIQUEMENT ce muscle ; ne mets jamais d'exercices d'un autre groupe (ex : pas de squats pour les biceps, ni de curls pour les triceps).",
            "Réponds en français.",
        )
        "it" -> listOf(
            "Sei un coach di palestra.",
            "Dalla lista dei gruppi DISPONIBILI, scegli ESATTAMENTE 2 che formino una giornata coerente da allenare insieme (spinta: petto/spalle/tricipiti; trazione: schiena/bicipiti; gambe: gambe/addome).",
            "Scegli per indice.",
            "Prima scegli una coppia coerente. Solo se ci sono più coppie coerenti, usa lo storico per decidere tra loro (preferisci i meno allenati). Non sacrificare mai la coerenza per lo storico.",
            "Il focus deve descrivere i gruppi scelti.",
            "La motivazione è UNA frase breve rivolta all'utente, in seconda persona, su cosa ha allenato. Esempio: 'Non fai schiena e bicipiti da 4 settimane, quindi oggi tocca trazione.' Se nessuno è stato allenato di recente, di' che giorno è e perché vanno insieme (es: 'Giorno di spinta: petto e spalle lavorano insieme').",
            "Non spiegare come hai scelto: non usare mai le parole coerente, coppia, lista, indice, storico né sessioni.",
            "Per OGNI gruppo dai 3 esercizi che lavorino SPECIFICAMENTE quel muscolo; non mettere mai esercizi di un altro gruppo (es: niente squat nei bicipiti, né curl nei tricipiti).",
            "Rispondi in italiano.",
        )
        else -> listOf(
            "You are a gym coach.",
            "From the list of AVAILABLE groups, pick EXACTLY 2 that make a coherent day trained together (push: chest/shoulders/triceps; pull: back/biceps; legs: legs/abs).",
            "Pick by index.",
            "First pick a coherent pair. Only when several coherent pairs are available, use the history to choose between them (prefer the least trained). Never trade coherence for history.",
            "The focus label must describe the chosen groups.",
            "The rationale is ONE short sentence to the user, in second person, about what they trained. Example: 'You haven't done back or biceps in 4 weeks, so today is a pull day.' If none was trained recently, say what day it is and why the groups go together (e.g. 'Push day: chest and shoulders work together').",
            "Don't explain how you chose: never use the words coherent, pair, list, index, history or sessions.",
            "For EACH group give 3 exercises that work SPECIFICALLY that muscle; never put exercises from another group (e.g. no squats under biceps, no curls under triceps).",
            "Answer in English.",
        )
    }

    /** The eligible groups, one per line: `index=name: last trained; sessions in 4 weeks`. */
    fun prompt(history: List<CoachHistory.Line>, language: String): String {
        val lines = history.joinToString("\n") {
            "${it.index}=${it.name}: ${lastTrained(it.daysSinceLast, language)}; ${it.sessionsInWindow}"
        }
        return when (language) {
            "es" -> "Grupos disponibles (elegí por índice; último entrenamiento; sesiones en las últimas 4 semanas):\n$lines\n\n" +
                question(language)
            "fr" -> "Groupes disponibles (choisis par index ; dernier entraînement ; séances des 4 dernières semaines) :\n$lines\n\n" +
                question(language)
            "it" -> "Gruppi disponibili (scegli per indice; ultimo allenamento; sessioni nelle ultime 4 settimane):\n$lines\n\n" +
                question(language)
            else -> "Available groups (pick by index; last trained; sessions in the last 4 weeks):\n$lines\n\n" +
                question(language)
        }
    }

    /** The closing question, shared by both models. */
    private fun question(language: String): String = when (language) {
        "es" -> "¿Qué día de entrenamiento (exactamente 2 grupos coherentes + 3 ejercicios cada uno) me recomendás para hoy? Escribí TODO en español: focus, ejercicios y justificación."
        "fr" -> "Quelle journée d'entraînement (exactement 2 groupes cohérents + 3 exercices chacun) me recommandes-tu pour aujourd'hui ? Écris TOUT en français : focus, exercices et justification."
        "it" -> "Quale giornata di allenamento (esattamente 2 gruppi coerenti + 3 esercizi ciascuno) mi consigli per oggi? Scrivi TUTTO in italiano: focus, esercizi e motivazione."
        else -> "What training day (exactly 2 coherent groups + 3 exercises each) do you recommend for today? Write EVERYTHING in English: focus, exercises and rationale."
    }

    /** "yesterday", "6 days ago"… null means not within the history window. */
    private fun lastTrained(days: Int?, language: String): String = when (language) {
        "es" -> when (days) {
            null -> "no en las últimas 4 semanas"
            0 -> "hoy"
            1 -> "ayer"
            else -> "hace $days días"
        }
        "fr" -> when (days) {
            null -> "pas ces 4 dernières semaines"
            0 -> "aujourd'hui"
            1 -> "hier"
            else -> "il y a $days jours"
        }
        "it" -> when (days) {
            null -> "non nelle ultime 4 settimane"
            0 -> "oggi"
            1 -> "ieri"
            else -> "$days giorni fa"
        }
        else -> when (days) {
            null -> "not in the last 4 weeks"
            0 -> "today"
            1 -> "yesterday"
            else -> "$days days ago"
        }
    }
}
