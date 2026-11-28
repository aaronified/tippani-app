package io.github.aaronified.tippani.listen

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID

/// A listening session made from files on the phone, kept until Audiobookshelf has it. [updatedAt] is the
/// last time the book was listened to, in milliseconds: ABS applies a session only if it is not older than
/// the progress it already holds, so the app just sends.
data class LocalSession(
    val id: String,
    val itemId: String,
    val startTime: Double,
    val currentTime: Double,
    val timeListening: Double,
    val duration: Double,
    val startedAt: Long,
    val updatedAt: Long,
    val displayTitle: String,
    val displayAuthor: String,
) {
    fun toJson(): JSONObject = JSONObject().put("id", id).put("itemId", itemId).put("startTime", startTime)
        .put("currentTime", currentTime).put("timeListening", timeListening).put("duration", duration)
        .put("startedAt", startedAt).put("updatedAt", updatedAt).put("displayTitle", displayTitle)
        .put("displayAuthor", displayAuthor)

    /// The body of `POST /api/session/local`, ABS's own session shape (playMethod 3 is local).
    fun toAbsJson(deviceId: String): JSONObject {
        val day = Date(updatedAt)
        return JSONObject()
            .put("id", id)
            .put("libraryItemId", itemId)
            .put("mediaType", "book")
            .put("displayTitle", displayTitle)
            .put("displayAuthor", displayAuthor)
            .put("duration", duration)
            .put("playMethod", 3)
            .put("mediaPlayer", "Tippani")
            .put("deviceInfo", JSONObject().put("clientName", "Tippani").put("deviceId", deviceId))
            .put("date", SimpleDateFormat("yyyy-MM-dd", Locale.ENGLISH).format(day))
            .put("dayOfWeek", SimpleDateFormat("EEEE", Locale.ENGLISH).format(day))
            .put("timeListening", timeListening)
            .put("startTime", startTime)
            .put("currentTime", currentTime)
            .put("startedAt", startedAt)
            .put("updatedAt", updatedAt)
    }

    companion object {
        fun fromJson(j: JSONObject) = LocalSession(
            j.optString("id"), j.optString("itemId"), j.optDouble("startTime"), j.optDouble("currentTime"),
            j.optDouble("timeListening"), j.optDouble("duration"), j.optLong("startedAt"), j.optLong("updatedAt"),
            j.optString("displayTitle"), j.optString("displayAuthor"),
        )
    }
}

/// The sessions waiting to be sent, and the one being listened to now.
///
/// Sent on events only (service start, the network returning, the next play, the app opening): there is no
/// timer. Each goes once, by its id, and is deleted when the server answers 200; a failure keeps it. The
/// session being listened to now is never sent until it ends.
class LocalSessions(private val kv: KeyValue, private val now: () -> Long = { System.currentTimeMillis() }) {
    private val lock = Mutex()

    @Volatile
    private var active: String? = null

    @Synchronized
    fun all(): List<LocalSession> {
        val text = kv.get(KEY) ?: return emptyList()
        return try {
            val a = JSONArray(text)
            (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { LocalSession.fromJson(it) } }
        } catch (e: Exception) {
            emptyList()
        }
    }

    @Synchronized
    private fun save(list: List<LocalSession>) {
        val a = JSONArray()
        list.forEach { a.put(it.toJson()) }
        kv.put(KEY, a.toString())
    }

    /// Starts a session for a book played from disk and returns its id.
    @Synchronized
    fun begin(itemId: String, title: String, author: String, startTime: Double, duration: Double): String {
        val id = UUID.randomUUID().toString()
        val t = now()
        save(all() + LocalSession(id, itemId, startTime, startTime, 0.0, duration, t, t, title, author))
        active = id
        return id
    }

    /// Records where the listener is and how long they listened since the last call. A local write only.
    @Synchronized
    fun update(id: String, currentTime: Double, listenedSeconds: Double) {
        val list = all()
        if (list.none { it.id == id }) return
        save(
            list.map {
                if (it.id != id) it else it.copy(
                    currentTime = currentTime,
                    timeListening = it.timeListening + listenedSeconds.coerceAtLeast(0.0),
                    updatedAt = if (listenedSeconds > 0) now() else it.updatedAt,
                )
            },
        )
    }

    /// The session ended: it can be sent now. One that never played is dropped.
    @Synchronized
    fun end(id: String) {
        if (active == id) active = null
        save(all().filterNot { it.id == id && it.timeListening <= 0.0 })
    }

    @Synchronized
    fun remove(id: String) {
        save(all().filterNot { it.id == id })
    }

    /// Sends every finished session. [send] throws when ABS cannot be reached or refuses; that one and the
    /// rest stay queued for the next event. Returns how many were sent.
    suspend fun uploadAll(send: suspend (LocalSession) -> Unit): Int = lock.withLock {
        var sent = 0
        for (s in all()) {
            if (s.id == active) continue
            if (s.timeListening <= 0.0) {
                remove(s.id)
                continue
            }
            try {
                send(s)
            } catch (e: AbsError) {
                break
            }
            remove(s.id)
            sent++
        }
        sent
    }

    private companion object {
        const val KEY = "sessions.local"
    }
}
