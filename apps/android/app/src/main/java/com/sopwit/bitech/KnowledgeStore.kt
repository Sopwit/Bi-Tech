package com.sopwit.bitech

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.Locale

class KnowledgeStore(private val context: Context) {
    private val dbFile = File(context.filesDir, "knowledge.db")
    private val prefs = context.getSharedPreferences("bitech_db_prefs", Context.MODE_PRIVATE)
    private val dbLock = Any()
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

    private val guideQuestions: List<Pair<String, List<String>>> = listOf(
        "Sınırlar ve yardım" to listOf("hangi durumlarda yapılmaz", "ne zaman yapılmaz", "ne zaman yardım almalıyım", "ne zaman doktora gidilir"),
        "Süre ve takip" to listOf("ne kadar süre kalır", "ne kadar süreyle", "ne kadar kalmalı", "ne kadar sürer", "kaç dakika sürer", "kaç gün sürer", "kaç saat sürer", "ne zaman değiştirilir", "ne sıklıkla", "ne sıklıkta", "kaç günde bir", "kaç günde"),
        "Hangi durumlarda kullanılır?" to listOf("hangi durumlarda yapılır", "hangi durumlarda kullanılır", "hangi konularda yapılır", "hangi konular da yapılır", "hangi konularda kullanılır", "ne zaman kullanılır", "ne zaman yapılır", "hangi durumlarda"),
        "Ne işe yarar?" to listOf("ne işe yarar", "neden kullanılır", "neden yapılır", "ne için kullanılır", "amacı nedir", "nedir"),
        "Nasıl uygulanır?" to listOf("nasıl uygulanır", "nasıl yapılır", "nasıl kullanılır", "adım adım", "nasıl bağlanır", "nasıl temizlenir", "nasıl hazırlanır"),
    )

    private fun appPackageStamp(): String {
        return runCatching {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            val manifestToken = runCatching {
                context.assets.open("knowledge-manifest.json").bufferedReader().use { it.readText().trim() }
            }.getOrNull()
            if (!manifestToken.isNullOrEmpty()) {
                manifestToken
            } else {
                "$versionCode:${info.lastUpdateTime}"
            }
        }.getOrDefault("unknown")
    }

    private fun validateDatabaseFile(file: File): Map<String, String> {
        val db = SQLiteDatabase.openDatabase(file.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
        try {
            val integrity = db.rawQuery("PRAGMA integrity_check", null).use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else ""
            }
            check(integrity == "ok") { "Bilgi paketi bütünlük kontrolünden geçemedi." }

            val metadata = mutableMapOf<String, String>()
            db.rawQuery("SELECT key, value FROM db_metadata", null).use { cursor ->
                while (cursor.moveToNext()) {
                    metadata[cursor.getString(0)] = cursor.getString(1)
                }
            }
            check(!metadata["schema_version"].isNullOrBlank()) { "Bilgi paketi şema sürümü eksik." }
            check(!metadata["content_version"].isNullOrBlank()) { "Bilgi paketi içerik sürümü eksik." }

            // Verify FTS5 index is readable on this device's SQLite build.
            db.rawQuery("SELECT count(*) FROM chunks_fts LIMIT 1", null).use { cursor ->
                check(cursor.moveToFirst()) { "Arama indeksi açılamadı." }
            }
            return metadata
        } finally {
            db.close()
        }
    }

    private fun installAssetDatabaseIfNeeded(targetStamp: String) {
        val savedStamp = prefs.getString("installed_db_stamp", null)
        if (dbFile.exists() && savedStamp == targetStamp) {
            return
        }
        val tempFile = File(context.filesDir, "knowledge.db.tmp")
        try {
            context.assets.open("knowledge.db").use { input ->
                FileOutputStream(tempFile).use { output ->
                    input.copyTo(output, bufferSize = 64 * 1024)
                    output.fd.sync()
                }
            }
            val metadata = validateDatabaseFile(tempFile)
            cachedDb?.let {
                if (it.isOpen) it.close()
                cachedDb = null
            }
            Files.move(
                tempFile.toPath(),
                dbFile.toPath(),
                StandardCopyOption.ATOMIC_MOVE,
                StandardCopyOption.REPLACE_EXISTING,
            )
            prefs.edit()
                .putString("installed_db_stamp", targetStamp)
                .putString("installed_schema_version", metadata["schema_version"])
                .putString("installed_content_version", metadata["content_version"])
                .apply()
        } catch (error: Throwable) {
            tempFile.delete()
            if (!dbFile.exists()) {
                throw error
            }
            // Keep existing valid copy if update failed; next open will retry.
        }
    }

    private inline fun <T> withDatabase(block: (SQLiteDatabase) -> T): T {
        synchronized(dbLock) {
            val stamp = appPackageStamp()
            val needsRefresh = !dbFile.exists() || prefs.getString("installed_db_stamp", null) != stamp
            if (needsRefresh) {
                installAssetDatabaseIfNeeded(stamp)
            }
            val existing = cachedDb
            val db = if (existing != null && existing.isOpen) {
                existing
            } else {
                SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY).also {
                    cachedDb = it
                }
            }
            return block(db)
        }
    }

    fun close() {
        synchronized(dbLock) {
            cachedDb?.close()
            cachedDb = null
        }
    }

    fun guideHeadings(query: String): List<String> {
        val normalized = query.replace("İ", "i").replace("I", "ı").lowercase(trLocale)
        return guideQuestions
            .filter { (_, phrases) -> phrases.any { normalized.contains(it) } }
            .map { (heading, _) -> heading }
    }

    fun sections(articleID: Long): List<ArticleSection> = withDatabase { db ->
        val sql = """
            SELECT id, section, body
            FROM chunks
            WHERE article_id = ? AND section NOT IN ('Bi-Tech örneği', 'Bi-Tech uygulama notu')
            ORDER BY ordinal, id
        """.trimIndent()
        val result = mutableListOf<ArticleSection>()
        db.rawQuery(sql, arrayOf(articleID.toString())).use { cursor ->
            while (cursor.moveToNext()) {
                result.add(
                    ArticleSection(
                        id = cursor.getLong(0),
                        title = cursor.getString(1),
                        text = cursor.getString(2),
                    ),
                )
            }
        }
        result
    }

    /**
     * Loads the full article record (a.body and complete attribution) by ID.
     * Used by Assistant "Tam metni aç" so the full article is shown rather than
     * only the matched search passage.
     */
    fun article(articleID: Long): Article? = withDatabase { db ->
        val sql = """
            SELECT a.id, a.title, a.body, s.publisher, s.revision, s.revision_url,
                   COALESCE(parent.name || ' / ', '') || category.name, s.license, a.record_type, a.category_id
            FROM articles a
            JOIN sources s ON s.id = a.source_id
            JOIN categories category ON category.id = a.category_id
            LEFT JOIN categories parent ON parent.id = category.parent_id
            WHERE a.id = ? AND a.review_status = 'editorial'
              AND (a.risk = 'general' OR a.record_type = 'directory')
            LIMIT 1
        """.trimIndent()
        queryArticles(db, sql, arrayOf(articleID.toString()), passages = false, limit = 1).firstOrNull()
    }

    /**
     * Loads offline official institution directory records so EmergencyScreen can
     * display authoritative institution names, scopes, and URLs even without
     * approved emergency cards or network access.
     */
    fun officialDirectories(): List<Article> = withDatabase { db ->
        val sql = """
            SELECT a.id, a.title, a.body, s.publisher, s.revision, s.revision_url,
                   COALESCE(parent.name || ' / ', '') || category.name, s.license, a.record_type, a.category_id
            FROM articles a
            JOIN sources s ON s.id = a.source_id
            JOIN categories category ON category.id = a.category_id
            LEFT JOIN categories parent ON parent.id = category.parent_id
            WHERE a.record_type = 'directory' AND a.review_status = 'editorial'
            ORDER BY a.id
        """.trimIndent()
        queryArticles(db, sql, emptyArray(), passages = false, limit = 100)
    }

    /**
     * Re-validates candidate passages against the local SQLite database before
     * passing them to the local LLM for grounded summary generation (parity with
     * iOS KnowledgeStore.verifiedClaims).
     */
    fun verifiedClaims(passages: List<Article>): List<GroundedClaim>? = withDatabase { db ->
        val verified = mutableListOf<GroundedClaim>()
        val sql = """
            SELECT a.id, a.title, c.body, s.publisher, s.revision, s.revision_url,
                   COALESCE(parent.name || ' / ', '') || category.name, s.license, a.record_type, a.category_id,
                   c.id, c.section, c.ordinal
            FROM chunks c
            JOIN articles a ON a.id = c.article_id
            JOIN sources s ON s.id = a.source_id
            JOIN categories category ON category.id = a.category_id
            LEFT JOIN categories parent ON parent.id = category.parent_id
            WHERE c.id = ? AND a.id = ? AND a.risk = 'general' AND a.record_type = 'article'
              AND a.category_id != 'stories' AND a.review_status = 'editorial'
              AND s.license = 'CC BY-SA 4.0'
            LIMIT 1
        """.trimIndent()
        for (candidate in passages) {
            val passage = candidate.passage ?: continue
            val row = queryArticles(
                db,
                sql,
                arrayOf(passage.id.toString(), candidate.articleID.toString()),
                passages = true,
                limit = 1,
            ).firstOrNull() ?: continue
            if (row.text.isNotBlank() && row.text == candidate.text) {
                verified.add(GroundedClaim(text = row.text, source = row, excerpt = row.text))
            }
        }
        verified.takeIf { it.isNotEmpty() }
    }

    fun stories(): List<Article> = withDatabase { db ->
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
        queryArticles(db, sql, emptyArray(), passages = false, limit = Int.MAX_VALUE)
    }

    fun categories(): List<LibraryCategory> = withDatabase { db ->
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
        result
    }

    fun databaseMetadata(): Map<String, String> = withDatabase { db ->
        val result = mutableMapOf<String, String>()
        runCatching {
            db.rawQuery("SELECT key, value FROM db_metadata", null).use { cursor ->
                while (cursor.moveToNext()) {
                    result[cursor.getString(0)] = cursor.getString(1)
                }
            }
        }
        result
    }

    fun approvedEmergencyCards(region: String): List<EmergencyCard> = withDatabase { db ->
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
        result
    }

    fun search(input: String, categoryID: String? = null, passages: Boolean = false): List<Article> = withDatabase { db ->
        val trimmed = input.trim()
        val terms = searchWords(trimmed).take(12)
        if (terms.isEmpty() && (trimmed.isNotEmpty() || passages)) return@withDatabase emptyList()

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
            return@withDatabase queryArticles(db, sql, args, passages = false, limit = 1000)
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
        // For library search (passages=false), scan in BM25 order and keep the first match per article_id
        // until 25 unique articles are collected. Do not LIMIT passages before deduplicating.
        val limitClause = if (passages) "LIMIT 5" else ""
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
            $limitClause
        """.trimIndent()
        queryArticles(
            db,
            sql,
            arrayOf(expr, categoryID, categoryID, categoryID),
            passages = passages,
            limit = if (passages) 5 else 25,
            dedupeByArticle = !passages,
        )
    }

    private fun queryArticles(
        db: SQLiteDatabase,
        sql: String,
        args: Array<String?>,
        passages: Boolean,
        limit: Int,
        dedupeByArticle: Boolean = false,
    ): List<Article> {
        val result = mutableListOf<Article>()
        val seenArticleIds = if (dedupeByArticle) mutableSetOf<Long>() else null
        db.rawQuery(sql, args).use { cursor ->
            while (cursor.moveToNext() && result.size < limit) {
                val articleId = cursor.getLong(0)
                if (seenArticleIds != null && !seenArticleIds.add(articleId)) {
                    continue
                }
                val evidence = if (passages && cursor.columnCount >= 13) {
                    PassageEvidence(cursor.getLong(10), cursor.getString(11), cursor.getInt(12))
                } else null
                result.add(
                    Article(
                        articleID = articleId,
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
