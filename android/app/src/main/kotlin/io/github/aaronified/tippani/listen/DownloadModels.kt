package io.github.aaronified.tippani.listen

import org.json.JSONArray
import org.json.JSONObject

enum class DlState(val code: String) {
    QUEUED("queued"),
    DOWNLOADING("downloading"),
    DONE("done"),
    FAILED("failed"),
    PAUSED("paused"),
}

/// Why a download is not going on. The codes are what the channel reports in `error`.
enum class DlError(val code: String) {
    STORAGE("storage"),
    NETWORK("network"),
    UNAUTHORISED("unauthorised"),
    WIFI("wifi"),
    OTHER("other"),
}

/// One audio file of a book. [size] is what the server reported (0 when it did not say; then the first
/// answer's length is used). [path] is the server route, never with a token.
data class DlTrack(
    val index: Int,
    val ext: String,
    val path: String,
    val size: Long,
    val offset: Double,
    val duration: Double,
    val mimeType: String,
) {
    val fileName: String get() = "$index.$ext"

    fun toJson(): JSONObject = JSONObject().put("index", index).put("ext", ext).put("path", path).put("size", size)
        .put("offset", offset).put("duration", duration).put("mimeType", mimeType)

    companion object {
        fun fromJson(j: JSONObject) = DlTrack(
            j.optInt("index"), j.optString("ext", "audio"), j.optString("path"), j.optLong("size"),
            j.optDouble("offset", 0.0), j.optDouble("duration", 0.0), j.optString("mimeType"),
        )
    }
}

/// The descriptive fields kept with a download so the book can be shown with no network.
data class Details(
    val narrator: String = "",
    val series: String = "",
    val description: String = "",
    val year: String = "",
)

/// What the server says a book is, enough to download it and to play it later with no network.
data class DownloadPlan(
    val title: String,
    val author: String,
    val duration: Double,
    val chapters: List<Chapter>,
    val tracks: List<DlTrack>,
    val details: Details = Details(),
) {
    companion object {
        /// Reads `GET /api/items/{id}?expanded=1`. Tracks come from `media.tracks`; a track's size and `ino`
        /// are read from the track itself or, failing that, from the matching entry of `media.audioFiles`.
        fun parse(itemId: String, item: JSONObject): DownloadPlan {
            val media = item.optJSONObject("media") ?: JSONObject()
            val meta = media.optJSONObject("metadata") ?: JSONObject()
            val audioFiles = HashMap<String, JSONObject>()
            media.optJSONArray("audioFiles")?.let { a ->
                for (i in 0 until a.length()) a.optJSONObject(i)?.let { audioFiles[it.optString("ino")] = it }
            }
            val raw = ArrayList<JSONObject>()
            val source = media.optJSONArray("tracks")?.takeIf { it.length() > 0 } ?: media.optJSONArray("audioFiles")
            source?.let { a -> for (i in 0 until a.length()) a.optJSONObject(i)?.let { raw.add(it) } }
            val sorted = raw.sortedBy { it.optDouble("startOffset", it.optDouble("index", 0.0)) }
            var running = 0.0
            val tracks = sorted.mapIndexed { i, t ->
                val url = t.optString("contentUrl")
                val ino = t.optString("ino").ifEmpty { url.substringAfterLast("/file/", "").substringBefore("?") }
                val file = audioFiles[ino]
                val fm = t.optJSONObject("metadata") ?: file?.optJSONObject("metadata")
                val size = fm?.optLong("size", 0L) ?: 0L
                val mime = t.optString("mimeType").ifEmpty { file?.optString("mimeType").orEmpty() }
                val duration = t.optDouble("duration", file?.optDouble("duration", 0.0) ?: 0.0)
                val offset = if (t.has("startOffset")) t.optDouble("startOffset") else running
                running = offset + duration
                val path = if (ino.isNotEmpty()) "/api/items/$itemId/file/$ino" else url.substringBefore("?")
                DlTrack(i, extOf(fm?.optString("ext").orEmpty(), mime, url), path, size, offset, duration, mime)
            }
            val chapters = ArrayList<Chapter>()
            media.optJSONArray("chapters")?.let { a ->
                for (i in 0 until a.length()) {
                    a.optJSONObject(i)?.let { chapters.add(Chapter(it.optString("title"), it.optDouble("start", 0.0), it.optDouble("end", 0.0))) }
                }
            }
            val series = meta.optJSONArray("series")?.optJSONObject(0)?.optString("name").orEmpty()
            val details = Details(
                narrator = meta.optString("narratorName"), series = series,
                description = meta.optString("description"), year = meta.optString("publishedYear"),
            )
            return DownloadPlan(
                meta.optString("title"), meta.optString("authorName"),
                media.optDouble("duration", tracks.sumOf { it.duration }), chapters, tracks.filter { it.path.isNotEmpty() },
                details,
            )
        }

        /// A file extension without the dot, safe as a file name.
        fun extOf(ext: String, mime: String, url: String): String {
            val e = ext.trim().trimStart('.').lowercase().filter { it.isLetterOrDigit() }.take(8)
            if (e.isNotEmpty()) return e
            return when (mime.lowercase()) {
                "audio/mpeg" -> "mp3"
                "audio/mp4", "audio/x-m4a" -> "m4a"
                "audio/flac" -> "flac"
                "audio/ogg" -> "ogg"
                "audio/opus" -> "opus"
                "audio/aac" -> "aac"
                "audio/webm" -> "webm"
                else -> url.substringBefore("?").substringAfterLast('.', "").lowercase().filter { it.isLetterOrDigit() }.take(8).ifEmpty { "audio" }
            }
        }
    }
}

/// A download as kept on disk and shown to Dart.
data class DlRecord(
    val itemId: String,
    val title: String,
    val author: String,
    val state: DlState,
    val error: DlError? = null,
    /// "ceiling" or "disk" when [error] is storage.
    val detail: String? = null,
    val duration: Double = 0.0,
    val chapters: List<Chapter> = emptyList(),
    val tracks: List<DlTrack> = emptyList(),
    val bytesDone: Long = 0,
    /// Null until the server has been asked; a book downloaded by an older build stays null until backfilled.
    val details: Details? = null,
) {
    val bytesTotal: Long get() = tracks.sumOf { it.size }

    fun toJson(): JSONObject = JSONObject().put("itemId", itemId).put("title", title).put("author", author)
        .put("state", state.code).put("error", error?.code ?: JSONObject.NULL).put("detail", detail ?: JSONObject.NULL)
        .put("duration", duration).put("bytesDone", bytesDone)
        .put("chapters", JSONArray().also { a ->
            chapters.forEach { a.put(JSONObject().put("title", it.title).put("start", it.start).put("end", it.end)) }
        })
        .put("tracks", JSONArray().also { a -> tracks.forEach { a.put(it.toJson()) } })
        .also { j ->
            details?.let {
                j.put("details", JSONObject().put("narrator", it.narrator).put("series", it.series)
                    .put("description", it.description).put("year", it.year))
            }
        }

    companion object {
        fun fromJson(j: JSONObject): DlRecord {
            val chapters = j.optJSONArray("chapters")?.let { a ->
                (0 until a.length()).mapNotNull { i ->
                    a.optJSONObject(i)?.let { Chapter(it.optString("title"), it.optDouble("start"), it.optDouble("end")) }
                }
            } ?: emptyList()
            val tracks = j.optJSONArray("tracks")?.let { a ->
                (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { DlTrack.fromJson(it) } }
            } ?: emptyList()
            return DlRecord(
                itemId = j.optString("itemId"),
                title = j.optString("title"),
                author = j.optString("author"),
                state = DlState.values().firstOrNull { it.code == j.optString("state") } ?: DlState.FAILED,
                error = if (j.isNull("error")) null else DlError.values().firstOrNull { it.code == j.optString("error") },
                detail = if (j.isNull("detail")) null else j.optString("detail"),
                duration = j.optDouble("duration", 0.0),
                chapters = chapters,
                tracks = tracks,
                bytesDone = j.optLong("bytesDone"),
                details = j.optJSONObject("details")?.let {
                    Details(it.optString("narrator"), it.optString("series"), it.optString("description"), it.optString("year"))
                },
            )
        }
    }
}

/// The downloads, kept in a [KeyValue]. Held in memory too, so reading a record costs nothing.
class DownloadStore(private val kv: KeyValue) {
    private val map = LinkedHashMap<String, DlRecord>()

    init {
        kv.get(KEY)?.let { text ->
            try {
                val a = JSONArray(text)
                for (i in 0 until a.length()) a.optJSONObject(i)?.let { DlRecord.fromJson(it).also { r -> map[r.itemId] = r } }
            } catch (e: Exception) {
                // A damaged list is the same as none: the files on disk are not touched.
            }
        }
    }

    @Synchronized
    fun all(): List<DlRecord> = map.values.toList()

    @Synchronized
    fun get(itemId: String): DlRecord? = map[itemId]

    /// [persist] false keeps a progress update in memory only.
    @Synchronized
    fun put(r: DlRecord, persist: Boolean = true) {
        map[r.itemId] = r
        if (persist) save()
    }

    @Synchronized
    fun remove(itemId: String) {
        map.remove(itemId)
        save()
    }

    private fun save() {
        val a = JSONArray()
        map.values.forEach { a.put(it.toJson()) }
        kv.put(KEY, a.toString())
    }

    private companion object {
        const val KEY = "downloads"
    }
}
