package com.sopwit.bitech

import java.util.Locale

/**
 * Exact port of iOS InferenceEngine.citedClaims and numeric verification.
 * Checks source IDs, uniqueness, length, URLs, SafetyRouter low-risk status,
 * decimal normalization (comma/dot), and Turkish number words.
 */
object ClaimVerifier {
    private val trLocale = Locale("tr", "TR")
    private val numberRegex = Regex("[+−-]?\\d+(?:[.,]\\d+)*")

    private val turkishNumberWords = mapOf(
        "sıfır" to "0", "bir" to "1", "iki" to "2", "üç" to "3", "dört" to "4",
        "beş" to "5", "altı" to "6", "yedi" to "7", "sekiz" to "8", "dokuz" to "9",
        "on" to "10", "yirmi" to "20", "otuz" to "30", "kırk" to "40", "elli" to "50",
        "altmış" to "60", "yetmiş" to "70", "seksen" to "80", "doksan" to "90",
        "yüz" to "100", "bin" to "1000",
    )

    fun citedClaims(output: String, evidence: List<GroundedClaim>): List<GroundedClaim>? {
        val trimmed = output.trim()
        if (trimmed == "0") return emptyList()
        val lines = trimmed.lines().filter { it.isNotBlank() }
        if (lines.size !in 1..2) return null

        val used = mutableSetOf<Int>()
        val claims = mutableListOf<GroundedClaim>()
        for (line in lines) {
            val fields = line.split("|")
            if (fields.size != 2) return null
            val number = fields[0].trim().toIntOrNull() ?: return null
            if (number !in 1..evidence.size || !used.add(number)) return null

            val statement = fields[1].trim()
            val reference = evidence[number - 1]
            if (statement.length !in 5..350) return null
            if (statement.none { it.isLetter() }) return null
            if (statement.contains("://")) return null
            if (!SafetyRouter.isLowRisk(statement)) return null
            if (!numbers(statement).all { it in numbers(reference.text) }) return null

            claims.add(GroundedClaim(text = statement, source = reference.source, excerpt = reference.text))
        }
        return claims
    }

    fun isAffirmativeVerdict(verdict: String): Boolean {
        val cleaned = verdict
            .trim()
            .trim { it.isWhitespace() || !it.isLetterOrDigit() }
            .uppercase(trLocale)
            .split(Regex("\\s+"))
            .firstOrNull()
        return cleaned == "EVET"
    }

    fun numbers(text: String): Set<String> {
        val values = mutableSetOf<String>()
        for (match in numberRegex.findAll(text)) {
            values.add(match.value.replace('−', '-').replace(',', '.'))
        }
        val tokens = text.lowercase(trLocale).split(Regex("[^\\p{L}]+"))
        for (token in tokens) {
            turkishNumberWords[token]?.let(values::add)
        }
        return values
    }
}
