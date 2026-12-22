package com.sopwit.bitech

import java.util.UUID

data class PassageEvidence(
    val id: Long,
    val section: String,
    val ordinal: Int,
)

data class ArticleSection(
    val id: Long,
    val title: String,
    val text: String,
)

data class Article(
    val articleID: Long,
    val passage: PassageEvidence? = null,
    val title: String,
    val text: String,
    val source: String,
    val revision: String,
    val sourceURL: String? = null,
    val category: String,
    val license: String,
    val licenseURL: String? = null,
    val sourceHistoryURL: String? = null,
    val authors: String = "",
    val sourceUpdatedAt: String = "",
    val sourceRetrievedAt: String? = null,
    val sourceChanges: String = "",
    val isSourceDirectory: Boolean = false,
    val categoryID: String = "",
) {
    val id: String
        get() = passage?.let { "passage-${it.id}" } ?: "article-$articleID"
}

data class LibraryCategory(
    val id: String,
    val name: String,
    val parentID: String?,
    val articleCount: Int,
)

data class EmergencyCard(
    val id: Long,
    val topic: String,
    val text: String,
    val source: String,
    val sourceURL: String,
    val sourceRevision: String,
    val license: String,
    val reviewedAt: String,
    val expiresAt: String,
)

enum class AnswerKind {
    GROUNDED_SUMMARY,
    GENERAL_AI,
    SOURCE_EXCERPT,
    INSUFFICIENT_EVIDENCE,
    EMERGENCY_CARD,
    RESTRICTED,
    UNAVAILABLE,
}

data class GroundedClaim(
    val text: String,
    val source: Article,
    val excerpt: String? = null,
) {
    val id: String get() = source.id
}

data class Answer(
    val kind: AnswerKind,
    val message: String,
    val sources: List<Article>,
    val claims: List<GroundedClaim> = emptyList(),
    val guideSections: List<ArticleSection> = emptyList(),
    val emergencyCard: EmergencyCard? = null,
    val generatedText: String? = null,
)

enum class ChatRole { USER, ASSISTANT }

data class ChatMessage(
    val id: String = UUID.randomUUID().toString(),
    val role: ChatRole,
    val text: String,
    val answer: Answer? = null,
)
