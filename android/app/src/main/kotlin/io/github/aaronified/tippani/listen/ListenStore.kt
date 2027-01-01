package io.github.aaronified.tippani.listen

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/// A string key-value store. SharedPreferences in the app, a map in a test.
interface KeyValue {
    fun get(key: String): String?
    fun put(key: String, value: String)
    fun remove(key: String)
}

/// [name] is the preferences file. The bookmark rows use their own (`listen_bookmarks`) so the backup rules can
/// name that file.
class PrefsKeyValue(context: Context, name: String = "listen_native") : KeyValue {
    private val prefs = context.applicationContext.getSharedPreferences(name, Context.MODE_PRIVATE)
    override fun get(key: String): String? = prefs.getString(key, null)
    override fun put(key: String, value: String) = prefs.edit().putString(key, value).apply()
    override fun remove(key: String) = prefs.edit().remove(key).apply()
}

/// A bookmark waiting to be sent. Identified by (itemId, time): a second press in the same second replaces it.
data class PendingBookmark(val itemId: String, val time: Int, val title: String, val createdAt: Long)

/// Bookmarks pressed while offline or while ABS failed, kept until they are sent. Idempotent by time, because
/// ABS keys a bookmark by it.
class BookmarkQueue(private val kv: KeyValue) {
    @Synchronized
    fun all(): List<PendingBookmark> {
        val text = kv.get(KEY) ?: return emptyList()
        return try {
            val a = JSONArray(text)
            (0 until a.length()).mapNotNull { i ->
                a.optJSONObject(i)?.let {
                    PendingBookmark(it.optString("itemId"), it.optInt("time"), it.optString("title"), it.optLong("createdAt"))
                }
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    @Synchronized
    fun add(b: PendingBookmark) {
        save(all().filterNot { it.itemId == b.itemId && it.time == b.time } + b)
    }

    @Synchronized
    fun remove(b: PendingBookmark) {
        save(all().filterNot { it.itemId == b.itemId && it.time == b.time })
    }

    private fun save(list: List<PendingBookmark>) {
        val a = JSONArray()
        for (b in list) {
            a.put(JSONObject().put("itemId", b.itemId).put("time", b.time).put("title", b.title).put("createdAt", b.createdAt))
        }
        kv.put(KEY, a.toString())
    }

    private companion object {
        const val KEY = "bookmarks.pending"
    }
}

/// The player settings Dart pushes with `setSettings`.
data class ListenSettings(
    val jumpBackSeconds: Int = 10,
    val jumpForwardSeconds: Int = 10,
    val disableAutoRewind: Boolean = false,
    val disableFade: Boolean = false,
    val chapterTrack: Boolean = false,
    /// Android Auto: the buttons in its back and forward slots (back, forward, speed or bookmark), and what its seek bar
    /// follows ("chapter" or "book").
    val carBack: String = "back",
    val carForward: String = "bookmark",
    val carSeek: String = "chapter",
    /// Downloads wait for an unmetered network.
    val wifiOnly: Boolean = true,
    /// A download that would take all downloads above this many bytes is refused. 0 or less: no ceiling.
    val storageCeilingBytes: Long = 5L * 1024 * 1024 * 1024,
    /// A downloaded book is deleted when it has been listened to the end.
    val deleteAfterFinishing: Boolean = false,
    /// Seconds of audio kept before and after a bookmark press (10 to 180).
    val bookmarkWindowBeforeSeconds: Int = 90,
    val bookmarkWindowAfterSeconds: Int = 30,
    /// Let the phone's default speech service transcribe a clip when it has no on-device recogniser. It may
    /// send the audio to a server, so it is off until the person turns it on.
    val allowOnlineSpeech: Boolean = false,
    /// Transcription refuses below this battery level, even on a charger. 10 is the lowest it can be set.
    val minBatteryPercent: Int = 15,
    /// The widgets are drawn with no background and white marks (the cover stays in colour) instead of on an accent block.
    val widgetMonochrome: Boolean = false,
    /// The twelve months in the app's language, joined by "|", for [bookmarkName]; '' until Dart has said.
    val monthNames: String = "",
) {
    /// The note of a bookmark whose press gave none (the notification, a widget, a car): "28 November 2026, 14:05", as
    /// the app writes it, with the month in the app's language, or in English when Dart has not said.
    fun bookmarkName(at: Date): String {
        val c = Calendar.getInstance(Locale.ENGLISH).apply { time = at }
        val month = monthNames.split("|").takeIf { it.size == 12 }?.get(c.get(Calendar.MONTH))
            ?: SimpleDateFormat("MMMM", Locale.ENGLISH).format(at)
        return String.format(
            Locale.ENGLISH, "%d %s %d, %02d:%02d",
            c.get(Calendar.DAY_OF_MONTH), month, c.get(Calendar.YEAR), c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE),
        )
    }

    fun toJson(): JSONObject = JSONObject()
        .put("bookmarkWindowBeforeSeconds", bookmarkWindowBeforeSeconds)
        .put("bookmarkWindowAfterSeconds", bookmarkWindowAfterSeconds)
        .put("allowOnlineSpeech", allowOnlineSpeech).put("minBatteryPercent", minBatteryPercent)
        .put("jumpBackSeconds", jumpBackSeconds).put("jumpForwardSeconds", jumpForwardSeconds)
        .put("disableAutoRewind", disableAutoRewind).put("disableFade", disableFade)
        .put("chapterTrack", chapterTrack)
        .put("carBack", carBack).put("carForward", carForward).put("carSeek", carSeek)
        .put("wifiOnly", wifiOnly).put("storageCeilingBytes", storageCeilingBytes)
        .put("deleteAfterFinishing", deleteAfterFinishing).put("widgetMonochrome", widgetMonochrome)
        .put("monthNames", monthNames)

    companion object {
        fun fromJson(j: JSONObject): ListenSettings {
            val d = ListenSettings()
            return ListenSettings(
                jumpBackSeconds = j.optInt("jumpBackSeconds", d.jumpBackSeconds).coerceIn(1, 600),
                jumpForwardSeconds = j.optInt("jumpForwardSeconds", d.jumpForwardSeconds).coerceIn(1, 600),
                disableAutoRewind = j.optBoolean("disableAutoRewind", d.disableAutoRewind),
                disableFade = j.optBoolean("disableFade", d.disableFade),
                chapterTrack = j.optBoolean("chapterTrack", d.chapterTrack),
                carBack = j.optString("carBack", d.carBack),
                carForward = j.optString("carForward", d.carForward),
                carSeek = j.optString("carSeek", d.carSeek),
                wifiOnly = j.optBoolean("wifiOnly", d.wifiOnly),
                storageCeilingBytes = j.optLong("storageCeilingBytes", d.storageCeilingBytes),
                deleteAfterFinishing = j.optBoolean("deleteAfterFinishing", d.deleteAfterFinishing),
                bookmarkWindowBeforeSeconds = j.optInt("bookmarkWindowBeforeSeconds", d.bookmarkWindowBeforeSeconds).coerceIn(10, 180),
                bookmarkWindowAfterSeconds = j.optInt("bookmarkWindowAfterSeconds", d.bookmarkWindowAfterSeconds).coerceIn(10, 180),
                allowOnlineSpeech = j.optBoolean("allowOnlineSpeech", d.allowOnlineSpeech),
                minBatteryPercent = j.optInt("minBatteryPercent", d.minBatteryPercent).coerceIn(10, 100),
                widgetMonochrome = j.optBoolean("widgetMonochrome", d.widgetMonochrome),
                monthNames = j.optString("monthNames", d.monthNames),
            )
        }
    }
}

/// What the service needs to start with no network and no Dart: the last book, with its chapters and files.
data class LastBook(
    val itemId: String,
    val title: String,
    val author: String,
    val coverUrl: String?,
    val position: Double,
    val duration: Double,
    val chapters: List<Chapter>,
    val tracks: List<AbsTrackInfo>,
    val playMethod: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("itemId", itemId).put("title", title).put("author", author).put("coverUrl", coverUrl ?: JSONObject.NULL)
        .put("position", position).put("duration", duration).put("playMethod", playMethod)
        .put("chapters", JSONArray().also { a ->
            chapters.forEach { a.put(JSONObject().put("title", it.title).put("start", it.start).put("end", it.end)) }
        })
        .put("tracks", JSONArray().also { a ->
            tracks.forEach {
                a.put(
                    JSONObject().put("index", it.index).put("contentUrl", it.contentUrl).put("mimeType", it.mimeType)
                        .put("offset", it.offset).put("duration", it.duration),
                )
            }
        })

    companion object {
        fun fromJson(j: JSONObject): LastBook {
            val chapters = j.optJSONArray("chapters")?.let { a ->
                (0 until a.length()).mapNotNull { i ->
                    a.optJSONObject(i)?.let { Chapter(it.optString("title"), it.optDouble("start"), it.optDouble("end")) }
                }
            } ?: emptyList()
            val tracks = j.optJSONArray("tracks")?.let { a ->
                (0 until a.length()).mapNotNull { i ->
                    a.optJSONObject(i)?.let {
                        AbsTrackInfo(it.optInt("index"), it.optString("contentUrl"), it.optString("mimeType"), it.optDouble("offset"), it.optDouble("duration"))
                    }
                }
            } ?: emptyList()
            return LastBook(
                j.optString("itemId"), j.optString("title"), j.optString("author"),
                if (j.isNull("coverUrl")) null else j.optString("coverUrl").ifEmpty { null },
                j.optDouble("position", 0.0), j.optDouble("duration", 0.0), chapters, tracks, j.optString("playMethod", "direct"),
            )
        }
    }
}

/// The small native store: active account, settings, last book, the pending-bookmark queue.
class ListenStore(val kv: KeyValue) {
    val bookmarks = BookmarkQueue(kv)

    var account: String?
        get() = kv.get("account")?.ifEmpty { null }
        set(v) = if (v == null) kv.remove("account") else kv.put("account", v)

    var settings: ListenSettings
        get() = kv.get("settings")?.let { runCatching { ListenSettings.fromJson(JSONObject(it)) }.getOrNull() } ?: ListenSettings()
        set(v) = kv.put("settings", v.toJson().toString())

    var lastBook: LastBook?
        get() = kv.get("lastBook")?.let { runCatching { LastBook.fromJson(JSONObject(it)) }.getOrNull() }
        set(v) = if (v == null) kv.remove("lastBook") else kv.put("lastBook", v.toJson().toString())

    /// True from the moment the reader closes the player until they start a book on purpose (ADR-0081). While it is true
    /// the last book is still remembered, with its position, for the "Continue listening" tile and for the library, but it is
    /// not brought back by itself: not when the app opens, and not when Android Auto or a headset asks to resume.
    var closed: Boolean
        get() = kv.get("closed") == "1"
        set(v) = if (v) kv.put("closed", "1") else kv.remove("closed")

    /// A stable id for this install, sent to ABS as the device id.
    fun deviceId(): String =
        kv.get("deviceId") ?: java.util.UUID.randomUUID().toString().also { kv.put("deviceId", it) }
}
