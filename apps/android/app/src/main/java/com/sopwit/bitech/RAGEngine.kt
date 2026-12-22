package com.sopwit.bitech

import java.util.Locale

/**
 * Mirrors iOS RAGEngine. SafetyRouter always runs first; critical and ambiguous
 * high-risk queries never reach the local LLM. Grounded mode is the default.
 */
object RAGEngine {
    private const val PRACTICAL_GUIDE_LICENSE = "Bi-Tech Özgün Rehber (uzman onaylı değildir)"

    suspend fun answer(
        query: String,
        useAI: Boolean,
        categoryID: String?,
        strictGroundedOnly: Boolean = true,
        selectedRegion: String? = null,
        searchPassages: (String, String?) -> List<Article>,
        approvedCards: (String) -> List<EmergencyCard>,
        sectionsForArticle: (Long) -> List<ArticleSection> = { emptyList() },
        guideHeadings: (String) -> List<String> = { emptyList() },
        verifyClaims: (List<Article>) -> List<GroundedClaim>? = { passages ->
            passages.map { GroundedClaim(text = it.text, source = it, excerpt = it.text) }.takeIf { it.isNotEmpty() }
        },
        generateOpen: (suspend (String, List<Article>) -> String?)? = null,
        generateGrounded: (suspend (String, List<GroundedClaim>) -> List<GroundedClaim>?)? = null,
    ): Answer {
        val effectiveRegion = selectedRegion?.trim()?.uppercase(Locale.ROOT)?.takeIf { it.isNotEmpty() }
            ?: Locale.getDefault().country.trim().uppercase(Locale.ROOT).takeIf { it.isNotEmpty() }

        when (val route = SafetyRouter.route(query)) {
            is SafetyRouter.Route.Emergency -> {
                val card = if (effectiveRegion != null) {
                    runCatching { SafetyRouter.card(route.topic, approvedCards(effectiveRegion)) }.getOrNull()
                } else null
                if (card != null) {
                    return Answer(
                        kind = AnswerKind.EMERGENCY_CARD,
                        message = "Uzman onaylı acil bilgi kartı. Bu sorgu yerel modele gönderilmedi.",
                        sources = emptyList(),
                        emergencyCard = card,
                    )
                }
                val num = SafetyRouter.emergencyNumberForRegion(effectiveRegion)
                val helpMessage = if (num != null) {
                    "Bu konu için bölgenizde onaylı bir acil bilgi kartı bulunamadı. Acil bir durum söz konusuysa hemen $num hattını arayın. Bu sorgu yerel modele gönderilmedi."
                } else {
                    "Bu konu için bölgenizde onaylı bir acil bilgi kartı bulunamadı. Acil bir durum varsa bulunduğunuz bölgenin yerel acil yardım hizmetine ulaşın. Bu sorgu yerel modele gönderilmedi."
                }
                return Answer(
                    kind = AnswerKind.RESTRICTED,
                    message = helpMessage,
                    sources = emptyList(),
                )
            }
            SafetyRouter.Route.Redirect -> {
                val num = SafetyRouter.emergencyNumberForRegion(effectiveRegion)
                val helpMessage = if (num != null) {
                    "Bu sorgu güvenli yanıt kapsamı dışında. Onaylı bir rehber bulunamadı; acil bir durum varsa $num hattına ulaşın. Bu sorgu yerel modele gönderilmedi."
                } else {
                    "Bu sorgu güvenli yanıt kapsamı dışında. Onaylı bir rehber bulunamadı; acil bir durum varsa yerel acil yardım hizmetine ulaşın. Bu sorgu yerel modele gönderilmedi."
                }
                return Answer(
                    kind = AnswerKind.RESTRICTED,
                    message = helpMessage,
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

        val first = matches.firstOrNull()
        if (first == null) {
            if (useAI && !strictGroundedOnly && generateOpen != null) {
                val text = generateOpen(query, emptyList())
                if (!text.isNullOrBlank()) {
                    return Answer(
                        kind = AnswerKind.GENERAL_AI,
                        message = "Genel sohbet · Kütüphane dışı yerel model yanıtı",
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

        // Practical guide questions always return the requested local section(s) without calling the model,
        // whether a model is installed or not.
        if (first.license == PRACTICAL_GUIDE_LICENSE) {
            val headings = guideHeadings(query)
            val sections = if (headings.isEmpty()) {
                emptyList()
            } else {
                sectionsForArticle(first.articleID).filter { it.title in headings }
            }
            return Answer(
                kind = AnswerKind.SOURCE_EXCERPT,
                message = "Çevrimdışı rehberden alıntı",
                sources = listOf(first),
                guideSections = sections,
            )
        }

        if (!useAI) {
            return Answer(
                AnswerKind.SOURCE_EXCERPT,
                "Yerel AI kapalı. Kütüphaneden bulunan pasajlar gösteriliyor.",
                matches,
            )
        }

        val eligible = matches.filter {
            it.license == "CC BY-SA 4.0" || it.license == PRACTICAL_GUIDE_LICENSE
        }.take(3)

        if (!strictGroundedOnly && generateOpen != null) {
            val text = generateOpen(query, eligible)
            if (!text.isNullOrBlank()) {
                return Answer(
                    kind = AnswerKind.GENERAL_AI,
                    message = "Genel sohbet · Kütüphane destekli yerel model yanıtı",
                    sources = eligible.ifEmpty { matches },
                    generatedText = text,
                )
            }
        }

        val strictEligible = matches.filter { it.license == "CC BY-SA 4.0" }.take(3)
        if (strictGroundedOnly && generateGrounded != null && strictEligible.isNotEmpty()) {
            val evidence = verifyClaims(strictEligible)
            if (!evidence.isNullOrEmpty()) {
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
                "Türkçe yanıt üretmek için doğrulanabilen kaynak pasajı yetersiz. Kütüphane sonuçları gösteriliyor.",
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
