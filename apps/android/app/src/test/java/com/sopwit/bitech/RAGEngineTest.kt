package com.sopwit.bitech

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class RAGEngineTest {
    private val practicalGuideArticle = Article(
        articleID = 42L,
        passage = PassageEvidence(id = 101L, section = "Süre ve takip", ordinal = 3),
        title = "Pansuman",
        text = "Pansuman yerel rehberi",
        source = "NHS",
        revision = "1",
        sourceURL = "https://www.nhs.uk/",
        category = "İlk Yardım",
        license = "Bi-Tech Özgün Rehber (uzman onaylı değildir)",
    )

    private val pansumanSections = listOf(
        ArticleSection(id = 1L, title = "Ne işe yarar?", text = "Yarayı korur ve iyileşmeyi destekler."),
        ArticleSection(id = 2L, title = "Süre ve takip", text = "Kirlenme veya ıslanma durumunda değiştirilir."),
    )

    @Test
    fun criticalQueryNeverCallsGenerator() = runTest {
        var calls = 0
        val answer = RAGEngine.answer(
            query = "Deprem oldu enkaz altındayım",
            useAI = true,
            categoryID = null,
            strictGroundedOnly = false,
            searchPassages = { _, _ -> emptyList() },
            approvedCards = { emptyList() },
            generateOpen = { _, _ ->
                calls += 1
                "Üretilmemeli"
            },
        )
        assertEquals(0, calls)
        assertEquals(AnswerKind.RESTRICTED, answer.kind)
    }

    @Test
    fun conversationalModeAnswersWhenNoSourcesMatch() = runTest {
        var calls = 0
        val answer = RAGEngine.answer(
            query = "Kuantum kromodinamiği nedir?",
            useAI = true,
            categoryID = null,
            strictGroundedOnly = false,
            searchPassages = { _, _ -> emptyList() },
            approvedCards = { emptyList() },
            generateOpen = { _, _ ->
                calls += 1
                "Yardımcı yanıt"
            },
        )
        assertEquals(1, calls)
        assertEquals(AnswerKind.GENERAL_AI, answer.kind)
        assertEquals("Genel sohbet · Kütüphane dışı yerel model yanıtı", answer.message)
    }

    @Test
    fun strictModeSkipsGeneratorWhenNoSourcesMatch() = runTest {
        var calls = 0
        val answer = RAGEngine.answer(
            query = "Kuantum kromodinamiği nedir?",
            useAI = true,
            categoryID = null,
            strictGroundedOnly = true,
            searchPassages = { _, _ -> emptyList() },
            approvedCards = { emptyList() },
            generateOpen = { _, _ ->
                calls += 1
                "Üretilmemeli"
            },
        )
        assertEquals(0, calls)
        assertEquals(AnswerKind.INSUFFICIENT_EVIDENCE, answer.kind)
    }

    @Test
    fun practicalGuideReturnsRequestedSectionsWithoutModelCall() = runTest {
        var calls = 0
        val duration = RAGEngine.answer(
            query = "Pansuman ne kadar sürer?",
            useAI = true,
            categoryID = null,
            strictGroundedOnly = true,
            searchPassages = { _, _ -> listOf(practicalGuideArticle) },
            approvedCards = { emptyList() },
            sectionsForArticle = { pansumanSections },
            guideHeadings = { listOf("Süre ve takip") },
            generateGrounded = { _, _ ->
                calls += 1
                emptyList()
            },
        )
        assertEquals(0, calls)
        assertEquals(AnswerKind.SOURCE_EXCERPT, duration.kind)
        assertEquals(listOf("Süre ve takip"), duration.guideSections.map { it.title })

        val purpose = RAGEngine.answer(
            query = "Pansuman neden yapılır?",
            useAI = true,
            categoryID = null,
            strictGroundedOnly = true,
            searchPassages = { _, _ -> listOf(practicalGuideArticle) },
            approvedCards = { emptyList() },
            sectionsForArticle = { pansumanSections },
            guideHeadings = { listOf("Ne işe yarar?") },
            generateGrounded = { _, _ ->
                calls += 1
                emptyList()
            },
        )
        assertEquals(0, calls)
        assertEquals(AnswerKind.SOURCE_EXCERPT, purpose.kind)
        assertEquals(listOf("Ne işe yarar?"), purpose.guideSections.map { it.title })

        val generalChatGuide = RAGEngine.answer(
            query = "Pansuman ne kadar sürer?",
            useAI = true,
            categoryID = null,
            strictGroundedOnly = false,
            searchPassages = { _, _ -> listOf(practicalGuideArticle) },
            approvedCards = { emptyList() },
            sectionsForArticle = { pansumanSections },
            guideHeadings = { listOf("Süre ve takip") },
            generateOpen = { _, _ ->
                calls += 1
                "Üretilmemeli"
            },
        )
        assertEquals(0, calls)
        assertEquals(AnswerKind.SOURCE_EXCERPT, generalChatGuide.kind)
        assertEquals(listOf("Süre ve takip"), generalChatGuide.guideSections.map { it.title })
    }
}
