package com.sopwit.bitech

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

data class LibraryImageEntry(
    val file: String,
    val source: String,
    val license: String,
    val author: String? = null,
    val filePageUrl: String? = null,
    val licenseUrl: String? = null,
)

/**
 * Loads offline LibraryImages from assets/LibraryImages/ asynchronously off the
 * main thread with an in-memory LruCache. Mirrors iOS LibraryImageStore.
 */
class LibraryImageStore(private val context: Context) {
    private val cache = LruCache<String, Bitmap>(100)

    private val entries: Map<String, LibraryImageEntry> by lazy {
        runCatching {
            val raw = context.assets.open("LibraryImages/manifest.json")
                .bufferedReader(Charsets.UTF_8)
                .use { it.readText() }
            val json = JSONObject(raw)
            buildMap {
                val keys = json.keys()
                while (keys.hasNext()) {
                    val title = keys.next()
                    val obj = json.getJSONObject(title)
                    put(
                        title,
                        LibraryImageEntry(
                            file = obj.getString("file"),
                            source = obj.optString("source"),
                            license = obj.optString("license"),
                            author = obj.optString("author").takeIf { it.isNotBlank() },
                            filePageUrl = obj.optString("file_page_url").takeIf { it.isNotBlank() },
                            licenseUrl = obj.optString("license_url").takeIf { it.isNotBlank() },
                        ),
                    )
                }
            }
        }.getOrDefault(emptyMap())
    }

    fun entry(title: String): LibraryImageEntry? = entries[title]

    val totalEntries: Int get() = entries.size

    val uniqueFiles: Int get() = entries.values.mapTo(mutableSetOf()) { it.file }.size

    suspend fun loadBitmap(title: String): Bitmap? {
        cache.get(title)?.let { return it }
        val entry = entries[title] ?: return null
        return withContext(Dispatchers.IO) {
            runCatching {
                context.assets.open("LibraryImages/${entry.file}").use { stream ->
                    BitmapFactory.decodeStream(stream)
                }
            }.getOrNull()?.also { cache.put(title, it) }
        }
    }
}
