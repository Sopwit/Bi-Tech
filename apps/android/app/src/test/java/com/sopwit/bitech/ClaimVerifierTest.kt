package com.sopwit.bitech

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ClaimVerifierTest {
    private fun sampleArticle(text: String) = Article(
        articleID = 1L,
        passage = PassageEvidence(1L, "Test", 1),
        title = "Pusula",
        text = text,
        source = "Türkçe Vikipedi",
        revision = "1",
        sourceURL = "https://tr.wikipedia.org/wiki/Pusula",
        category = "Hayatta kalma / Harita ve yön bulma",
        license = "CC BY-SA 4.0",
    )

    @Test
    fun acceptsValidGroundedClaimAndDecimalNormalization() {
        val article = sampleArticle("Süre 1,5 dakikadır.")
        val evidence = listOf(GroundedClaim(text = article.text, source = article))
        val parsed = ClaimVerifier.citedClaims("1|Ölçülen süre 1.5 dakikadır.", evidence)
        assertNotNull(parsed)
        assertEquals(1, parsed?.size)
    }

    @Test
    fun rejectsNewTurkishNumberWordAndLinksAndHighRisk() {
        val article = sampleArticle("Pusula yön gösterir.")
        val evidence = listOf(GroundedClaim(text = article.text, source = article))
        assertNull(ClaimVerifier.citedClaims("1|Pusula üç farklı yön gösterir.", evidence))
        assertNull(ClaimVerifier.citedClaims("1|Detaylar https://example.com adresindedir.", evidence))
        assertNull(ClaimVerifier.citedClaims("1|Kanamanız varsa müdahale edin.", evidence))
    }

    @Test
    fun parsesFlexibleAffirmativeVerdict() {
        assertTrue(ClaimVerifier.isAffirmativeVerdict("EVET"))
        assertTrue(ClaimVerifier.isAffirmativeVerdict("  evet. "))
        assertFalse(ClaimVerifier.isAffirmativeVerdict("HAYIR"))
    }
}
