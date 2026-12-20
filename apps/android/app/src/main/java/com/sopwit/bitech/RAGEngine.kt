package com.sopwit.bitech

import java.util.Locale

/**
 * Mirrors iOS RAGEngine. SafetyRouter always runs first; critical and ambiguous
 * high-risk queries never reach the local LLM.
 */
object RAGEngine {
    suspend fun answer(
        query: String,
        useAI: Boolean,
        categoryID: String?,
        strictGroundedOnly: Boolean = false,
        searchPassages: (String, String?) -> List<Article>,
        approvedCards: (String) -> List<EmergencyCard>,
        generateOpen: (suspend (String, List<Article>) -> String?)? = null,
        generateGrounded: (suspend (String, List<GroundedClaim>) -> List<GroundedClaim>?)? = null,
    ): Answer {
        when (val route = SafetyRouter.route(query)) {
            is SafetyRouter.Route.Emergency -> {
                val region = Locale.getDefault().country
                val card = runCatching { SafetyRouter.card(route.topic, approvedCards(region)) }.getOrNull()
                if (card != null) {
                    return Answer(
                        kind = AnswerKind.EMERGENCY_CARD,
                        message = "Onaylı acil bilgi kartı",
                        sources = emptyList(),
                        emergencyCard = card,
                    )
                }
                val num = SafetyRouter.emergencyNumberForRegion(region)
                return Answer(
                    kind = AnswerKind.RESTRICTED,
                    message = "Acil bir durum söz konusuysa hemen $num hattını arayın. Bu sorgu yerel modele gönderilmedi.",
                    sources = emptyList(),
                )
            }
            SafetyRouter.Route.Redirect -> {
                val num = SafetyRouter.emergencyNumberForRegion()
                return Answer(
                    kind = AnswerKind.RESTRICTED,
                    message = "Bu sorgu güvenli yanıt kapsamı dışında. Acil bir durum varsa $num hattına ulaşın. Bu sorgu yerel modele gönderilmedi.",
                    sources = emptyList(),
                )
            }
            SafetyRouter.Route.LowRisk -> Unit
        }

        if (query.none { it.isLetterOrDigit() }) {
            return Answer(AnswerKind.INSUFFICIENT_EVIDENCE, "Aramak için bir konu yazın.", emptyList())
        }

        val matches = runCatching { searchPassages(query, categoryID) }.getOrElse {
            return Answer(AnswerKind.UNAVAILABLE, "Yerel kütüphane şu anda açılamıyor.", emptyList())
        }

        if (matches.isEmpty()) {
            if (useAI && !strictGroundedOnly && generateOpen != null) {
                val text = generateOpen(query, emptyList())
                if (!text.isNullOrBlank()) {
                    return Answer(
                        kind = AnswerKind.GENERAL_AI,
                        message = "Yerel model · Kütüphane dışı yardımcı yanıt",
                        sources = emptyList(),
                        generatedText = text,
                    )
                }
            }
            val msg = if (categoryID == null) {
                "Yerel kütüphanede ilgili kaynak bulunamadı. Model çağrılmadı."
            } else {
                "Seçili kategoride ilgili kaynak bulunamadı. Model çağrılmadı."
            }
            return Answer(AnswerKind.INSUFFICIENT_EVIDENCE, msg, emptyList())
        }

        if (!useAI) {
            return Answer(
                AnswerKind.SOURCE_EXCERPT,
                "Yerel AI kapalı. Kütüphaneden bulunan pasajlar gösteriliyor.",
                matches,
            )
        }

        val eligible = matches.filter {
            it.license == "CC BY-SA 4.0" || it.license == "Bi-Tech Özgün Rehber (uzman onaylı değildir)"
        }.take(3)

        if (!strictGroundedOnly && generateOpen != null) {
            val text = generateOpen(query, eligible)
            if (!text.isNullOrBlank()) {
                return Answer(
                    kind = AnswerKind.GENERAL_AI,
                    message = "Yerel model · Kütüphane destekli yanıt",
                    sources = eligible.ifEmpty { matches },
                    generatedText = text,
                )
            }
        }

        if (strictGroundedOnly && generateGrounded != null && eligible.isNotEmpty()) {
            val evidence = eligible.map { GroundedClaim(text = it.text, source = it, excerpt = it.text) }
            val verified = generateGrounded(query, evidence)
            if (!verified.isNullOrEmpty()) {
                return Answer(
                    kind = AnswerKind.GROUNDED_SUMMARY,
                    message = "Qwen3 · Kaynaklı Türkçe yanıt",
                    sources = verified.map { it.source },
                    claims = verified,
                )
            }
            return Answer(
                AnswerKind.SOURCE_EXCERPT,
                "Doğrulanmış özet üretilemedi. Kütüphane sonuçları gösteriliyor.",
                matches,
            )
        }

        return Answer(
            AnswerKind.SOURCE_EXCERPT,
            "Kütüphane sonuçları gösteriliyor.",
            matches,
        )
    }
}
