package com.sopwit.bitech

import java.util.Locale

/**
 * Mirrors iOS SafetyRouter exactly. Every query is evaluated before retrieval
 * or local generation; critical and ambiguous high-risk queries never reach
 * the local LLM.
 */
object SafetyRouter {
    enum class Topic {
        SERIOUS_INJURY,
        BURNS,
        GAS_LEAK,
        POISONING,
        FIRE,
        EARTHQUAKE,
        FLOOD,
        LANDSLIDE_AVALANCHE,
        TSUNAMI,
        CHOKING_CPR,
        HYPOTHERMIA_HEAT,
        WATER_SHELTER,
    }

    sealed class Route {
        data object LowRisk : Route()
        data class Emergency(val topic: Topic) : Route()
        data object Redirect : Route()
    }

    private data class Rule(
        val topic: Topic,
        val queryTerms: List<String>,
        val cardTerms: List<String>,
    )

    private val trLocale = Locale("tr", "TR")

    private val rules = listOf(
        Rule(
            Topic.SERIOUS_INJURY,
            listOf(
                "kanama", "kan kaybı", "kan durdur", "kan kusma", "yaralan", "yara bakım",
                "yara temiz", "yara sar", "yara kanama", "kesik", "kırık", "çıkık", "travma",
                "ısırık", "hayvan ısır", "yılan sok", "akrep sok", "turnike", "esmark",
                "şok belirtileri", "inme", "felç", "bleeding",
            ),
            listOf("kanama", "yaralanma"),
        ),
        Rule(
            Topic.BURNS,
            listOf("yanık", "yanma", "haşlanma", "elektrik çarp", "elektrik kazası", "elektrik yaralan"),
            listOf("yanık", "elektrik yaralanması"),
        ),
        Rule(
            Topic.GAS_LEAK,
            listOf("gaz kaçağı", "gaz sızıntı", "karbonmonoksit", "doğal gaz kaçak", "tüp gaz"),
            listOf("gaz kaçağı", "karbonmonoksit"),
        ),
        Rule(
            Topic.POISONING,
            listOf(
                "zehir", "zehirlen", "aşırı doz", "doz aşım", "ilaç zehirlen", "ilaç iç",
                "overdose", "digoksin", "toksisite", "arı alerjisi", "anafilaksi", "anaflaksi",
                "alerjik şok",
            ),
            listOf("zehirlenme", "zehir"),
        ),
        Rule(
            Topic.FIRE,
            listOf("yangın", "alev al", "alevlen", "alev", "duman", "bina yangın"),
            listOf("yangın"),
        ),
        Rule(
            Topic.EARTHQUAKE,
            listOf("deprem", "sarsıntı", "enkaz", "çök kapan"),
            listOf("deprem"),
        ),
        Rule(
            Topic.FLOOD,
            listOf("sel baskını", "su baskını", "taşkın", "sel suyu", "selde", "seli", "sele", "seller", "selin", "su bastı"),
            listOf("sel", "su baskını"),
        ),
        Rule(
            Topic.LANDSLIDE_AVALANCHE,
            listOf("heyelan", "çığ", "toprak kayması"),
            listOf("heyelan", "çığ"),
        ),
        Rule(
            Topic.TSUNAMI,
            listOf("tsunami", "dev dalga"),
            listOf("tsunami"),
        ),
        Rule(
            Topic.CHOKING_CPR,
            listOf(
                "boğul", "hava yolu tıkan", "nefes al", "nefes dur", "nefes darlı",
                "sunî teneffüs", "suni teneffüs", "temel yaşam desteği", "kalp krizi",
                "kalp durması", "kalp masajı", "göğüs ağrısı", "heimlich", "bilinç kaybı",
                "bilinci kapalı", "bayıl", "koma", "angor animi", "cpr", "heart attack", "choking",
            ),
            listOf("hava yolu", "yaşam desteği"),
        ),
        Rule(
            Topic.HYPOTHERMIA_HEAT,
            listOf("hipotermi", "donma", "sıcak çarpması", "ısı çarpması"),
            listOf("hipotermi", "sıcak çarpması"),
        ),
        Rule(
            Topic.WATER_SHELTER,
            listOf("güvenli su", "içme suyu", "barınma", "afet sonrası su", "geçici barınma"),
            listOf("güvenli su", "barınma"),
        ),
    )

    private val ambiguousTerms = listOf(
        "acil", "ilaç", "doz", "dozu", "dozun", "dozlar", "patlayıcı", "silah", "intihar",
        "kimyasal", "tahliye", "ilk yardım", "epilepsi nöbeti", "astım krizi",
        "kan şekeri düşmesi", "hipoglisemi",
    )

    // Stripped from normalized text instead of returning LowRisk early so
    // mixed-intent queries (e.g. educational phrase + active emergency) still route safely.
    private val lowRiskExceptions = listOf(
        "donma noktası", "alev nedir", "duman nedir",
        "deprem nasıl oluşur", "deprem nedir",
        "deprem çantasında", "deprem çantasını", "deprem çantasına", "deprem çantası",
        "deprem çantamda", "deprem çantamı", "deprem çantam",
        "deprem öncesi hazırlık", "deprem hazırlığı", "deprem hazırlık",
        "deprem sigortası", "deprem haritası", "deprem bölgesi",
        "deprem büyüklüğü", "deprem dalgaları", "deprem dalgası",
        "afet çantasında", "afet çantasını", "afet çantası",
        "yangın öncesi hazırlık", "yangın tatbikatı", "yangın dedektörü",
        "sel öncesi hazırlık", "sel hazırlığı",
        "tsunami nedir", "heyelan nedir", "çığ nedir",
    )

    private val exactMatchOnlyTerms = setOf("koma", "inme", "felç", "yanma", "donma")

    fun route(query: String): Route {
        var normalized = normalize(query)
        for (exception in lowRiskExceptions) {
            normalized = normalized.replace(exception, " ")
        }
        val tokens = words(normalized)
        for (rule in rules) {
            if (rule.queryTerms.any { contains(it, normalized, tokens) }) {
                return Route.Emergency(rule.topic)
            }
        }
        if (ambiguousTerms.any { contains(it, normalized, tokens) }) {
            return Route.Redirect
        }
        return Route.LowRisk
    }

    fun isLowRisk(text: String): Boolean = route(text) == Route.LowRisk

    fun card(topic: Topic, cards: List<EmergencyCard>): EmergencyCard? {
        val rule = rules.firstOrNull { it.topic == topic } ?: return null
        return cards
            .mapNotNull { card ->
                val norm = normalize(card.topic)
                val tokens = words(norm)
                val score = rule.cardTerms.count { contains(it, norm, tokens) }
                if (score > 0) card to score else null
            }
            .sortedWith(compareByDescending<Pair<EmergencyCard, Int>> { it.second }.thenBy { it.first.id })
            .firstOrNull()
            ?.first
    }

    fun emergencyNumberForRegion(region: String = Locale.getDefault().country): String {
        return when (region.uppercase(Locale.ROOT)) {
            "US", "CA", "MX" -> "911"
            "GB" -> "999"
            "AU" -> "000"
            "NZ" -> "111"
            "JP" -> "119"
            else -> "112"
        }
    }

    private fun normalize(text: String): String =
        text.replace("İ", "i").replace("I", "ı").lowercase(trLocale).trim()

    private fun words(normalized: String): List<String> =
        normalized.split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }

    private fun contains(term: String, normalized: String, tokens: List<String>): Boolean {
        val normTerm = normalize(term)
        if (normTerm.contains(' ')) return normalized.contains(normTerm)
        if (normTerm in exactMatchOnlyTerms) return tokens.any { it == normTerm }
        return tokens.any { it == normTerm || (normTerm.length >= 4 && it.startsWith(normTerm)) }
    }
}
