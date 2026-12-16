package io.github.aaronified.tippani.listen.clips

import io.github.aaronified.tippani.listen.AbsError
import io.github.aaronified.tippani.listen.BookmarkQueue
import io.github.aaronified.tippani.listen.KeyValue
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import kotlin.math.abs
import kotlin.math.floor

/// Where a bookmark has got to. The order is the pipeline: pending, clipped, transcribed, queued (Dart wrote
/// the one-quote file), titled (the ABS title is the transcript's first words).
enum class BookmarkState(val code: String) {
    PENDING("pending"),
    CLIPPED("clipped"),
    TRANSCRIBED("transcribed"),
    QUEUED("queued"),
    TITLED("titled"),
    ;

    companion object {
        fun of(code: String?): BookmarkState = values().firstOrNull { it.code == code } ?: PENDING
    }
}

/// One bookmark press. The row is written first, before the ABS call and before any audio, and every later
/// step only moves it forward.
data class BookmarkRow(
    val uuid: String,
    val itemId: String,
    val bookTitle: String,
    val author: String,
    val isbn: String = "",
    val asin: String = "",
    val language: String = "",
    val positionSeconds: Double,
    val chapterTitle: String = "",
    val createdAt: Long,
    val state: BookmarkState = BookmarkState.PENDING,
    /// Path of the clip, relative to nothing: an absolute path in the app's files. Null until it is encoded.
    val clipPath: String? = null,
    val transcript: String? = null,
    /// Why the last attempt to transcribe, or to make a clip, failed. Null when it has not failed.
    val transcribeError: String? = null,
    /// The ABS bookmark at [time] has been created.
    val absSynced: Boolean = false,
    /// The ABS title has been changed to the transcript's excerpt.
    val titleSent: Boolean = false,
    /// Where the clip starts in the whole book, and how long it is. Null on a row made before the portion screen
    /// existed (its window is then worked out from the press and the settings).
    val clipStart: Double? = null,
    val clipSeconds: Double? = null,
    /// The sentences of the whole clip with start and end in seconds from the clip's start. Empty when the engine
    /// gives no times (the phone's speech service).
    val sentences: List<TimedSentence> = emptyList(),
    /// The portion the reader chose, in seconds in the whole book. Null until they have chosen.
    val portionStart: Double? = null,
    val portionEnd: Double? = null,
) {
    /// The whole second ABS keys the bookmark by.
    val time: Int get() = floor(positionSeconds).toInt()

    /// Whether [position] (seconds in the book) is within what this bookmark stands for: the portion the reader chose,
    /// else the clip taken around the press, else the second pressed. The player's bookmark mark is lit for all of it, so
    /// hearing the same lines again lights it again.
    fun covers(position: Double, beforeSeconds: Int = 0, afterSeconds: Int = 0): Boolean {
        val ps = portionStart
        val pe = portionEnd
        val cs = clipStart
        val cl = clipSeconds
        val (from, to) = when {
            ps != null && pe != null -> ps to pe
            cs != null && cl != null -> cs to cs + cl
            // Pending: no clip yet, so the window the clip will take stands in, and the mark does not shrink to
            // one second just because the audio has not been cut.
            else -> maxOf(0.0, time - beforeSeconds.toDouble()) to time + 1.0 + afterSeconds
        }
        return position >= from && position < to
    }

    fun toMap(): Map<String, Any?> = mapOf(
        "uuid" to uuid, "itemId" to itemId, "bookTitle" to bookTitle, "author" to author,
        "isbn" to isbn.ifEmpty { null }, "asin" to asin.ifEmpty { null }, "language" to language.ifEmpty { null },
        "positionSeconds" to positionSeconds, "chapterTitle" to chapterTitle.ifEmpty { null },
        "createdAt" to createdAt, "state" to state.code, "transcript" to transcript,
        "hasClip" to (clipPath != null), "transcribeError" to transcribeError, "absSynced" to absSynced,
        "clipStartSeconds" to clipStart, "clipSeconds" to clipSeconds,
        "sentences" to sentences.map { mapOf("text" to it.text, "start" to it.start, "end" to it.end) },
        "portionStart" to portionStart, "portionEnd" to portionEnd,
    )

    fun toJson(): JSONObject = JSONObject()
        .put("uuid", uuid).put("itemId", itemId).put("bookTitle", bookTitle).put("author", author)
        .put("isbn", isbn).put("asin", asin).put("language", language)
        .put("positionSeconds", positionSeconds).put("chapterTitle", chapterTitle).put("createdAt", createdAt)
        .put("state", state.code).put("clipPath", clipPath ?: JSONObject.NULL)
        .put("transcript", transcript ?: JSONObject.NULL).put("transcribeError", transcribeError ?: JSONObject.NULL)
        .put("absSynced", absSynced).put("titleSent", titleSent)
        .put("clipStart", clipStart ?: JSONObject.NULL).put("clipSeconds", clipSeconds ?: JSONObject.NULL)
        .put("sentences", JSONArray().also { a -> sentences.forEach { a.put(JSONObject().put("text", it.text).put("start", it.start).put("end", it.end)) } })
        .put("portionStart", portionStart ?: JSONObject.NULL).put("portionEnd", portionEnd ?: JSONObject.NULL)

    companion object {
        private fun JSONObject.str(k: String): String? = if (isNull(k)) null else optString(k)
        private fun JSONObject.num(k: String): Double? = if (isNull(k) || !has(k)) null else optDouble(k).takeIf { !it.isNaN() }

        fun fromJson(j: JSONObject): BookmarkRow = BookmarkRow(
            uuid = j.optString("uuid"), itemId = j.optString("itemId"), bookTitle = j.optString("bookTitle"),
            author = j.optString("author"), isbn = j.optString("isbn"), asin = j.optString("asin"),
            language = j.optString("language"), positionSeconds = j.optDouble("positionSeconds", 0.0),
            chapterTitle = j.optString("chapterTitle"), createdAt = j.optLong("createdAt"),
            state = BookmarkState.of(j.optString("state")), clipPath = j.str("clipPath"),
            transcript = j.str("transcript"), transcribeError = j.str("transcribeError"),
            absSynced = j.optBoolean("absSynced"), titleSent = j.optBoolean("titleSent"),
            clipStart = j.num("clipStart"), clipSeconds = j.num("clipSeconds"),
            sentences = j.optJSONArray("sentences")?.let { a ->
                (0 until a.length()).mapNotNull { i ->
                    a.optJSONObject(i)?.let { TimedSentence(it.optString("text"), it.optDouble("start"), it.optDouble("end")) }
                }
            } ?: emptyList(),
            portionStart = j.num("portionStart"), portionEnd = j.num("portionEnd"),
        )
    }
}

/// What the press needs to know about a book and may not have: the ids and language ABS gave when the book was
/// opened, kept per item so a press from Android Auto with no network still has them.
data class ItemMeta(val isbn: String = "", val asin: String = "", val language: String = "")

class ItemMetaStore(private val kv: KeyValue) {
    @Synchronized
    fun get(itemId: String): ItemMeta {
        val text = kv.get(KEY) ?: return ItemMeta()
        return try {
            JSONObject(text).optJSONObject(itemId)?.let { ItemMeta(it.optString("isbn"), it.optString("asin"), it.optString("language")) } ?: ItemMeta()
        } catch (e: Exception) {
            ItemMeta()
        }
    }

    @Synchronized
    fun put(itemId: String, m: ItemMeta) {
        if (m == ItemMeta()) return
        val all = try {
            JSONObject(kv.get(KEY) ?: "{}")
        } catch (e: Exception) {
            JSONObject()
        }
        all.put(itemId, JSONObject().put("isbn", m.isbn).put("asin", m.asin).put("language", m.language))
        kv.put(KEY, all.toString())
    }

    private companion object {
        const val KEY = "bookmarks.itemmeta"
    }
}

/// The bookmark rows, kept in a [KeyValue] of their own (the `listen_bookmarks` preferences file, which the
/// backup rules leave out). The whole list is written on every change, so a kill leaves either the old list or
/// the new one. Rows are held in memory too.
class BookmarkStore(private val kv: KeyValue, private val newId: () -> String = { UUID.randomUUID().toString() }) {
    private val rows = ArrayList<BookmarkRow>()

    /// Called after every change, on whatever thread made it.
    @Volatile
    var listener: (() -> Unit)? = null

    init {
        kv.get(KEY)?.let { text ->
            try {
                val a = JSONArray(text)
                for (i in 0 until a.length()) a.optJSONObject(i)?.let { rows.add(BookmarkRow.fromJson(it)) }
            } catch (e: Exception) {
                // A damaged list is the same as none; clips on disk are not touched.
            }
        }
    }

    @Synchronized
    fun all(): List<BookmarkRow> = rows.toList()

    @Synchronized
    fun get(uuid: String): BookmarkRow? = rows.firstOrNull { it.uuid == uuid }

    fun list(state: BookmarkState?): List<BookmarkRow> = all().filter { state == null || it.state == state }

    /// Writes the row for a press. A press within a second of an earlier one on the same item shares that row (and
    /// so its ABS bookmark and clip); one more than a second apart is a row of its own. Returns the row and whether
    /// it is new.
    fun press(
        itemId: String,
        bookTitle: String,
        author: String,
        meta: ItemMeta,
        positionSeconds: Double,
        chapterTitle: String,
        createdAt: Long,
    ): Pair<BookmarkRow, Boolean> {
        val result: Pair<BookmarkRow, Boolean>
        synchronized(this) {
            val near = rows.firstOrNull { it.itemId == itemId && abs(it.positionSeconds - positionSeconds) <= 1.0 }
            if (near != null) return near to false
            val row = BookmarkRow(
                uuid = newId(), itemId = itemId, bookTitle = bookTitle, author = author,
                isbn = meta.isbn, asin = meta.asin, language = meta.language,
                positionSeconds = positionSeconds, chapterTitle = chapterTitle, createdAt = createdAt,
            )
            rows.add(row)
            save()
            result = row to true
        }
        listener?.invoke()
        return result
    }

    /// Idempotent by uuid: a row that is there already is left as it is.
    fun add(row: BookmarkRow) {
        synchronized(this) {
            if (rows.any { it.uuid == row.uuid }) return
            rows.add(row)
            save()
        }
        listener?.invoke()
    }

    /// Changes one row under the lock. Returns the new row, or null when there is none.
    fun update(uuid: String, change: (BookmarkRow) -> BookmarkRow): BookmarkRow? {
        val out: BookmarkRow
        synchronized(this) {
            val i = rows.indexOfFirst { it.uuid == uuid }
            if (i < 0) return null
            val next = change(rows[i])
            if (next == rows[i]) return next
            rows[i] = next
            save()
            out = next
        }
        listener?.invoke()
        return out
    }

    fun remove(uuid: String): BookmarkRow? {
        val gone: BookmarkRow
        synchronized(this) {
            val i = rows.indexOfFirst { it.uuid == uuid }
            if (i < 0) return null
            gone = rows.removeAt(i)
            save()
        }
        listener?.invoke()
        return gone
    }

    /// The ABS bookmark at [time] on [itemId] now exists, so every row it covers says so.
    fun markAbsSynced(itemId: String, time: Int) {
        var changed = false
        synchronized(this) {
            for (i in rows.indices) {
                val r = rows[i]
                if (r.itemId == itemId && r.time == time && !r.absSynced) {
                    rows[i] = r.copy(absSynced = true)
                    changed = true
                }
            }
            if (changed) save()
        }
        if (changed) listener?.invoke()
    }

    fun snapshot(state: BookmarkState? = null): List<Map<String, Any?>> = list(state).map { it.toMap() }

    private fun save() {
        val a = JSONArray()
        rows.forEach { a.put(it.toJson()) }
        kv.put(KEY, a.toString())
    }

    private companion object {
        const val KEY = "bookmarks.rows"
    }
}

/// Sends the queued ABS bookmarks. The queue entry stays until ABS has the bookmark, and ABS upserts by time, so
/// a kill between the send and the removal only sends it twice to one bookmark.
class BookmarkFlusher(
    private val queue: BookmarkQueue,
    private val rows: BookmarkStore,
    private val send: suspend (itemId: String, time: Int, title: String) -> Unit,
) {
    /// Stops at the first failure (offline or failing): the rest wait for the next event.
    suspend fun flush(): Int {
        var sent = 0
        for (p in queue.all()) {
            try {
                send(p.itemId, p.time, p.title)
            } catch (e: AbsError) {
                break
            }
            rows.markAbsSynced(p.itemId, p.time)
            queue.remove(p)
            sent++
        }
        return sent
    }
}
