package com.sopwit.bitech

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.util.Locale

class KnowledgeStore(private val context: Context) {
    private val dbFile = File(context.filesDir, "knowledge.db")
    private var cachedDb: SQLiteDatabase? = null

    private val trLocale = Locale("tr", "TR")

    private val questionWords = setOf(
        "nedir", "nasıl", "ne", "demek", "nelerdir", "neler", "bir", "ve", "ile", "hakkında",
        "çalışır", "bana", "söyle", "anlat", "açıkla", "detaylı", "kısa", "bilgi", "ver",
        "kullanılır", "kullanırım", "kullanacağım", "kullancam", "kullanmak", "kullan",
        "yapılır", "yaparım", "yapacağım", "yapcam", "yapmak", "işe", "yarar",
        "mi", "mı", "mu", "mü", "için", "gibi", "kadar", "olan", "var", "yok", "bu", "şu", "o",
        "da", "de", "ta", "te", "ya", "veya", "ama", "fakat", "en", "çok", "daha", "hangi",
    )

    private val turkishSuffixes = listOf(
        "larımızdan", "lerimizden", "larından", "lerinden", "larımızda", "lerimizde",
        "larını", "lerini", "larının", "lerinin", "larına", "lerine", "larında", "lerinde",
        "lardan", "lerden", "sından", "sinden", "daki", "deki", "taki", "teki",
        "ların", "lerin", "lara", "lere", "ları", "leri", "ında", "inde", "unda", "ünde",
        "nın", "nin", "nun", "nün", "dan", "den", "tan", "ten", "cam", "cem",
        "lar", "ler", "lık", "lik", "luk", "lük", "da", "de", "ta", "te",
        "ın", "in", "un", "ün", "ı", "i", "u", "ü", "a", "e",
    )

    private val turkishSynonyms = mapOf(
        "gemici" to listOf("izbarço"),
        "ilmek" to listOf("düğüm", "halka"),
        "kropi" to listOf("sekizli"),
        "çakı" to listOf("bıçak", "alet"),
        "çadır" to listOf("barınak"),
        "kıvılcım" to listOf("ateş"),
        "çıra" to listOf("ateş"),
        "lamba" to listOf("fener", "aydınlatma"),
        "kuzey" to listOf("pusula", "kutup"),
        "radyo" to listOf("telsiz", "haberleşme"),
        "düdük" to listOf("sinyal", "haberleşme"),
        "dezenfektan" to listOf("hijyen", "sabun"),
        "filtre" to listOf("arıtma", "süzme"),
        "üşüme" to listOf("hipotermi", "ısı"),
        "taşkın" to listOf("sel"),
        "yaralanma" to listOf("kanama", "sargı"),
    )

    private fun openDatabase(): SQLiteDatabase {
        cachedDb?.let { if (it.isOpen) return it }
        if (!dbFile.exists()) {
            context.assets.open("knowledge.db").use { input ->
                dbFile.outputStream().use { output -> input.copyTo(output) }
            }
        }
        val db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
        cachedDb = db
        return db
    }

    fun close() {
        cachedDb?.close()
        cachedDb = null
    }

    fun stories(): List<Article> {
        val db = openDatabase()
        val sql = """
            SELECT a.id, a.title, a.body, s.publisher, s.revision, s.revision_url,
                   COALESCE(parent.name || ' / ', '') || category.name, s.license, a.record_type, a.category_id
            FROM articles a
            JOIN sources s ON s.id = a.source_id
            JOIN categories category ON category.id = a.category_id
            LEFT JOIN categories parent ON parent.id = category.parent_id
            WHERE a.category_id = 'stories' AND a.review_status = 'editorial'
            ORDER BY a.id
        """.trimIndent()
        return queryArticles(db, sql, emptyArray(), passages = false)
    }

    fun categories(): List<LibraryCategory> {
        val db = openDatabase()
        val sql = """
            WITH RECURSIVE descendants(root_id, id) AS (
                SELECT id, id FROM categories
                UNION ALL
                SELECT d.root_id, c.id
                FROM categories c JOIN descendants d ON c.parent_id = d.id
            ),
            indexed_articles AS (
                SELECT DISTINCT a.id, a.category_id
                FROM chunks c JOIN articles a ON a.id = c.article_id
                WHERE length(trim(c.body)) > 0 AND a.review_status = 'editorial'
                  AND (a.risk = 'general' OR a.record_type = 'directory')
            )
            SELECT category.id, category.name, category.parent_id, COUNT(DISTINCT a.id)
            FROM categories category
            JOIN descendants d ON d.root_id = category.id
            LEFT JOIN indexed_articles a ON a.category_id = d.id
            GROUP BY category.id, category.name, category.parent_id, category.sort_order
            ORDER BY category.parent_id IS NOT NULL, category.sort_order, category.id
        """.trimIndent()
        val result = mutableListOf<LibraryCategory>()
        db.rawQuery(sql, null).use { cursor ->
            while (cursor.moveToNext()) {
                result.add(
                    LibraryCategory(
                        id = cursor.getString(0),
                        name = cursor.getString(1),
                        parentID = if (cursor.isNull(2)) null else cursor.getString(2),
                        articleCount = cursor.getInt(3),
                    ),
                )
            }
        }
        return result
    }

    fun databaseMetadata(): Map<String, String> {
        val db = openDatabase()
        val result = mutableMapOf<String, String>()
        runCatching {
            db.rawQuery("SELECT key, value FROM db_metadata", null).use { cursor ->
                while (cursor.moveToNext()) {
                    result[cursor.getString(0)] = cursor.getString(1)
                }
            }
        }
        return result
    }

    fun approvedEmergencyCards(region: String): List<EmergencyCard> {
        val db = openDatabase()
        val sql = """
            SELECT id, topic, approved_text, source, source_url, source_revision, license, reviewed_at, expires_at
            FROM emergency_cards
            WHERE region = ? AND language = 'tr' AND review_status = 'approved'
              AND date(reviewed_at) <= date('now') AND date(expires_at) > date('now')
              AND length(trim(reviewer)) > 0 AND length(trim(approved_text)) > 0
            ORDER BY topic, id
        """.trimIndent()
        val result = mutableListOf<EmergencyCard>()
        db.rawQuery(sql, arrayOf(region)).use { cursor ->
            while (cursor.moveToNext()) {
                val url = cursor.getString(4)
                if (url.startsWith("https://")) {
                    result.add(
                        EmergencyCard(
                            id = cursor.getLong(0),
                            topic = cursor.getString(1),
                            text = cursor.getString(2),
                            source = cursor.getString(3),
                            sourceURL = url,
                            sourceRevision = cursor.getString(5),
                            license = cursor.getString(6),
                            reviewedAt = cursor.getString(7),
                            expiresAt = cursor.getString(8),
                        ),
                    )
                }
            }
        }
        return result
    }

    fun search(input: String, categoryID: String? = null, passages: Boolean = false): List<Article> {
        val db = openDatabase()
        val trimmed = input.trim()
        val terms = searchWords(trimmed).take(12)
        if (terms.isEmpty() && (trimmed.isNotEmpty() || passages)) return emptyList()

        val available = if (passages) {
            "a.risk = 'general' AND a.record_type = 'article' AND a.category_id != 'stories'"
        } else {
            "(a.risk = 'general' OR a.record_type = 'directory')"
        }

        if (terms.isEmpty()) {
            val sql = """
                SELECT a.id, a.title, a.body, s.publisher, s.revision, s.revision_url,
                       COALESCE(parent.name || ' / ', '') || category.name, s.license, a.record_type, a.category_id
                FROM articles a
                JOIN sources s ON s.id = a.source_id
                JOIN categories category ON category.id = a.category_id
                LEFT JOIN categories parent ON parent.id = category.parent_id
                WHERE $available AND a.review_status = 'editorial'
                  AND (? IS NULL OR category.id = ? OR category.parent_id = ?)
                ORDER BY CASE a.record_type WHEN 'directory' THEN 0 ELSE 1 END, a.id LIMIT 1000
            """.trimIndent()
            val args = arrayOf(categoryID, categoryID, categoryID)
            return queryArticles(db, sql, args, passages = false)
        }

        val groups = terms.map { term ->
            val stem = turkishStem(term)
            val variants = buildSet {
                add(term)
                if (stem != term) add(stem)
                turkishSynonyms[term]?.let(::addAll)
                turkishSynonyms[stem]?.let(::addAll)
            }
            "(" + variants.joinToString(" OR ") { if (it.length >= 4) "\"$it\"*" else "\"$it\"" } + ")"
        }
        val expr = groups.joinToString(if (passages) " AND " else " OR ")
        val bodyCol = if (passages) "c.body" else "a.body"
        val sql = """
            SELECT a.id, a.title, $bodyCol, s.publisher, s.revision, s.revision_url,
                   COALESCE(parent.name || ' / ', '') || category.name, s.license, a.record_type, a.category_id,
                   c.id, c.section, c.ordinal
            FROM chunks_fts JOIN chunks c ON c.id = chunks_fts.rowid
            JOIN articles a ON a.id = c.article_id
            JOIN sources s ON s.id = a.source_id
            JOIN categories category ON category.id = a.category_id
            LEFT JOIN categories parent ON parent.id = category.parent_id
            WHERE chunks_fts MATCH ? AND $available AND a.review_status = 'editorial'
              AND (? IS NULL OR category.id = ? OR category.parent_id = ?)
            ORDER BY bm25(chunks_fts, 5.0, 3.0, 1.0, 0.1), a.id, c.ordinal
            LIMIT ${if (passages) 5 else 25}
        """.trimIndent()
        return queryArticles(db, sql, arrayOf(expr, categoryID, categoryID, categoryID), passages = passages)
    }

    private fun queryArticles(db: SQLiteDatabase, sql: String, args: Array<String?>, passages: Boolean): List<Article> {
        val result = mutableListOf<Article>()
        db.rawQuery(sql, args).use { cursor ->
            while (cursor.moveToNext()) {
                val evidence = if (passages && cursor.columnCount >= 13) {
                    PassageEvidence(cursor.getLong(10), cursor.getString(11), cursor.getInt(12))
                } else null
                result.add(
                    Article(
                        articleID = cursor.getLong(0),
                        passage = evidence,
                        title = cursor.getString(1),
                        text = cursor.getString(2),
                        source = cursor.getString(3),
                        revision = cursor.getString(4),
                        sourceURL = cursor.getString(5),
                        category = cursor.getString(6),
                        license = cursor.getString(7),
                        isSourceDirectory = cursor.getString(8) == "directory",
                        categoryID = cursor.getString(9),
                    ),
                )
            }
        }
        return result
    }

    private fun searchWords(text: String): List<String> =
        text.lowercase(trLocale)
            .split(Regex("[^\\p{L}\\p{N}]+"))
            .filter { it.length >= 2 && it !in questionWords }

    private fun turkishStem(token: String): String {
        if (token in setOf("yakcam", "yakacağım", "yakarım")) return "yak"
        var word = token
        repeat(2) {
            val matched = turkishSuffixes.firstOrNull { word.endsWith(it) && word.length - it.length >= 4 }
            if (matched != null) word = word.removeSuffix(matched) else return word
        }
        return word
    }
}
