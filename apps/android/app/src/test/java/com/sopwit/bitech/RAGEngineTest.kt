package com.sopwit.bitech

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class RAGEngineTest {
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
            query = "xyzqwe12345",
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
        assertEquals("Yerel model · Kütüphane dışı yardımcı yanıt", answer.message)
    }

    @Test
    fun strictModeSkipsGeneratorWhenNoSourcesMatch() = runTest {
        var calls = 0
        val answer = RAGEngine.answer(
            query = "xyzqwe12345",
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
}
