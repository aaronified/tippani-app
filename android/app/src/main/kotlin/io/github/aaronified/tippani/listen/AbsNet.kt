package io.github.aaronified.tippani.listen

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.Authenticator
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.Route
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

/// Why a call to Audiobookshelf failed. The names are what the channel reports in `state.error`.
enum class AbsFailure(val code: String) {
    /// The refresh token was refused while online: the person has to sign in again.
    UNAUTHORISED("unauthorised"),

    /// No answer. Never a sign-out.
    NETWORK("network"),

    /// The server failed or answered something unexpected.
    SERVER("server"),
    OTHER("other"),
}

/// [detail] is the Tippani server's own plain words when a gateway call failed (`{"error": "..."}`), else empty.
class AbsError(val failure: AbsFailure, val status: Int = 0, val detail: String = "") : Exception(failure.code)

/// Where the connection JSON lives. In the app it is the Keystore vault entry of the active account; a test
/// uses a map. The JSON is what Dart's AbsConnection wrote: {"serverUrl", "tokens": {access, refresh, ...}}.
interface ConnectionStore {
    fun read(): String?
    fun write(json: String)
}

data class AbsTokens(val access: String, val refresh: String)

data class AbsConnection(val serverUrl: String, val tokens: AbsTokens, val raw: JSONObject)

data class AbsTrackInfo(val index: Int, val contentUrl: String, val mimeType: String, val offset: Double, val duration: Double)

data class AbsPlay(
    val sessionId: String,
    val itemId: String,
    val startTime: Double,
    val duration: Double,
    val playMethod: String,
    val chapters: List<Chapter>,
    val tracks: List<AbsTrackInfo>,
    /// From the session's `mediaMetadata`, when the server sends it. Empty when unknown.
    val isbn: String = "",
    val asin: String = "",
    val language: String = "",
)

data class AbsBookmarkInfo(val itemId: String, val time: Int, val title: String, val createdAt: Long)

/// The native Audiobookshelf client: the calls the player makes, and the one place that refreshes tokens.
///
/// The Dart client in lib/listen/abs/abs_client.dart is the tested reference and this follows it. Refresh
/// tokens rotate, so exactly one refresh runs at a time (a mutex), the new pair is written to the store
/// before anything else uses it, and a caller that finds the stored access token already changed uses that
/// one instead of refreshing again. Nothing here logs a token, a header or a body.
///
/// When [gateway] is given and usable (ADR-0056), control calls go to the Tippani server's gateway and the bytes go to
/// Audiobookshelf with the short-lived token the server hands out; the phone's own tokens are not used then and never
/// reach the Tippani server. Otherwise everything below is the direct path, unchanged.
class AbsNet(
    private val store: ConnectionStore,
    baseClient: OkHttpClient = OkHttpClient(),
    private val gateway: TippaniGateway? = null,
) {
    private val mutex = Mutex()

    /// Calls that are short: the connect and read limits match the Dart client's 20 s.
    private val client: OkHttpClient = baseClient.newBuilder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(20, TimeUnit.SECONDS)
        .build()

    /// For a browse call from Android Auto (ADR-0084): short limits, so a listing that does not answer ends and the car shows what the
    /// phone has. The player, the downloads and every other call keep the 20-second limits above.
    private val browseClient: OkHttpClient = client.newBuilder()
        .connectTimeout(3, TimeUnit.SECONDS)
        .readTimeout(8, TimeUnit.SECONDS)
        .callTimeout(12, TimeUnit.SECONDS)
        .build()

    fun connection(): AbsConnection? {
        val text = store.read() ?: return null
        return try {
            val j = JSONObject(text)
            val t = j.optJSONObject("tokens") ?: return null
            val access = t.optString("access")
            val url = j.optString("serverUrl").trimEnd('/')
            if (access.isEmpty() || url.isEmpty()) null else AbsConnection(url, AbsTokens(access, t.optString("refresh")), j)
        } catch (e: Exception) {
            null
        }
    }

    /// The vault JSON as it stands now (what `refreshTokens` returns to Dart).
    fun rawConnection(): String? = store.read()

    /// Where Audiobookshelf is: the address the Tippani server gave when the gateway is in use, else the phone's own.
    fun serverUrl(): String? =
        (if (gateway?.usableCached() == true) gateway.address() else null) ?: connection()?.serverUrl

    /// Whether control calls go through the Tippani server now (reads the choice when it is old).
    suspend fun viaGateway(): Boolean = gateway?.usable() == true

    /// The last reading of why the gateway is not in use, with no request (null: none made yet).
    fun gatewayReasonCached(): GatewayReason? = if (gateway == null) GatewayReason.NOT_SET_UP else gateway.reasonCached()

    /// Why the gateway is not in use (see [GatewayReason]); not set up when there is no gateway.
    suspend fun gatewayReason(): GatewayReason = gateway?.reason() ?: GatewayReason.NOT_SET_UP

    /// The phone's network changed (see [TippaniGateway.networkChanged]).
    fun networkChanged() {
        gateway?.networkChanged()
    }

    /// The last choice with no request, for code that cannot wait.
    fun viaGatewayCached(): Boolean = gateway?.usableCached() == true

    /// Refreshes the pair unless the stored access token is no longer [stale], in which case another caller
    /// already did and the stored one is returned with no request. Throws [AbsError].
    suspend fun refreshAfter(stale: String): AbsTokens = mutex.withLock {
        val c = connection() ?: throw AbsError(AbsFailure.UNAUTHORISED)
        if (c.tokens.access != stale) return@withLock c.tokens
        if (c.tokens.refresh.isEmpty()) throw AbsError(AbsFailure.UNAUTHORISED)
        val req = Request.Builder()
            .url(c.serverUrl + "/auth/refresh")
            .header("x-refresh-token", c.tokens.refresh)
            .post(ByteArray(0).toRequestBody(null))
            .build()
        val response = try {
            withContext(Dispatchers.IO) { client.newCall(req).execute() }
        } catch (e: IOException) {
            throw AbsError(AbsFailure.NETWORK)
        }
        response.use { r ->
            if (r.code == 401 || r.code == 403) throw AbsError(AbsFailure.UNAUTHORISED, r.code)
            if (r.code != 200) throw AbsError(AbsFailure.SERVER, r.code)
            val body = try {
                r.body?.string().orEmpty()
            } catch (e: IOException) {
                throw AbsError(AbsFailure.NETWORK)
            }
            val root = try {
                JSONObject(body)
            } catch (e: Exception) {
                throw AbsError(AbsFailure.SERVER, r.code)
            }
            val user = root.optJSONObject("user") ?: root
            val access = user.optString("accessToken")
            if (access.isEmpty()) throw AbsError(AbsFailure.SERVER, r.code)
            val refresh = user.optString("refreshToken").ifEmpty { c.tokens.refresh }
            val next = AbsTokens(access, refresh)
            // Written before it is returned, so a crash after this line cannot lose the rotated token.
            val raw = JSONObject(c.raw.toString())
            val tokens = raw.optJSONObject("tokens") ?: JSONObject().also { raw.put("tokens", it) }
            tokens.put("access", access)
            tokens.put("refresh", refresh)
            store.write(raw.toString())
            next
        }
    }

    // ---- plumbing

    private class Reply(val status: Int, val body: String)

    private val json = "application/json".toMediaType()

    private suspend fun send(method: String, path: String, body: JSONObject?, access: String, serverUrl: String, browse: Boolean = false): Reply {
        val rb = if (body != null) body.toString().toRequestBody(json) else if (method == "POST") ByteArray(0).toRequestBody(null) else null
        val req = Request.Builder()
            .url(serverUrl + path)
            .header("Authorization", "Bearer $access")
            .method(method, rb)
            .build()
        return try {
            withContext(Dispatchers.IO) {
                (if (browse) browseClient else client).newCall(req).execute().use { r -> Reply(r.code, r.body?.string().orEmpty()) }
            }
        } catch (e: IOException) {
            throw AbsError(AbsFailure.NETWORK)
        }
    }

    /// An authorised call. A 401 refreshes once (under the mutex) and the call is retried once.
    private suspend fun authed(method: String, path: String, body: JSONObject? = null, browse: Boolean = false): String {
        if (viaGateway()) return gateway!!.relay(method, path, body, browse)
        val c = connection() ?: throw AbsError(AbsFailure.UNAUTHORISED)
        var r = send(method, path, body, c.tokens.access, c.serverUrl, browse)
        if (r.status == 401) {
            val fresh = refreshAfter(c.tokens.access)
            r = send(method, path, body, fresh.access, c.serverUrl, browse)
        }
        if (r.status == 401 || r.status == 403) throw AbsError(AbsFailure.UNAUTHORISED, r.status)
        if (r.status !in 200..299) throw AbsError(AbsFailure.SERVER, r.status)
        return r.body
    }

    /// ABS answers many writes with a bare `OK`, so a body that is not JSON is null.
    private fun obj(text: String): JSONObject? = try {
        JSONObject(text)
    } catch (e: Exception) {
        null
    }

    // ---- the calls

    suspend fun openPlaySession(itemId: String, deviceId: String): AbsPlay {
        val body = JSONObject()
            .put("deviceInfo", JSONObject().put("clientName", "Tippani").put("deviceId", deviceId))
            .put("mediaPlayer", "Tippani")
            .put("forceDirectPlay", true)
            .put("forceTranscode", false)
            .put("supportedMimeTypes", JSONArray(MIME_TYPES))
        val j = obj(authed("POST", "/api/items/$itemId/play", body)) ?: throw AbsError(AbsFailure.SERVER)
        return parsePlay(j)
    }

    suspend fun sync(sessionId: String, currentTime: Double, listened: Double, duration: Double) {
        authed(
            "POST", "/api/session/$sessionId/sync",
            JSONObject().put("currentTime", currentTime).put("timeListened", listened).put("duration", duration),
        )
    }

    suspend fun close(sessionId: String, currentTime: Double, listened: Double) {
        authed(
            "POST", "/api/session/$sessionId/close",
            JSONObject().put("currentTime", currentTime).put("timeListened", listened),
        )
    }

    suspend fun createBookmark(itemId: String, time: Int, title: String) {
        authed("POST", "/api/me/item/$itemId/bookmark", JSONObject().put("time", time).put("title", title))
    }

    /// Changes the title of the bookmark at [time]. ABS 2.38 has `PATCH /api/me/item/{id}/bookmark`; a server
    /// that answers 404 or 405 to it gets a delete and a create at the same time key instead, which is how ABS
    /// "updates" a bookmark on older versions. Either way the result is one bookmark at [time] with [title], so a
    /// repeat after a lost answer is harmless.
    suspend fun updateBookmarkTitle(itemId: String, time: Int, title: String) {
        try {
            authed("PATCH", "/api/me/item/$itemId/bookmark", JSONObject().put("time", time).put("title", title))
        } catch (e: AbsError) {
            if (e.failure != AbsFailure.SERVER || (e.status != 404 && e.status != 405)) throw e
            try {
                authed("DELETE", "/api/me/item/$itemId/bookmark/$time")
            } catch (d: AbsError) {
                // Already gone is fine; the create below puts it back.
                if (d.failure != AbsFailure.SERVER || d.status != 404) throw d
            }
            createBookmark(itemId, time, title)
        }
    }

    /// The user's bookmarks for one item, from `GET /api/me`.
    suspend fun bookmarks(itemId: String): List<AbsBookmarkInfo> {
        val j = obj(authed("GET", "/api/me")) ?: return emptyList()
        val list = j.optJSONArray("bookmarks") ?: return emptyList()
        val out = ArrayList<AbsBookmarkInfo>()
        for (i in 0 until list.length()) {
            val b = list.optJSONObject(i) ?: continue
            if (b.optString("libraryItemId") != itemId) continue
            out.add(AbsBookmarkInfo(itemId, b.optInt("time"), b.optString("title"), b.optLong("createdAt")))
        }
        return out
    }

    /// `GET /api/items/{id}?expanded=1`: the item with its tracks, audio files and chapters, for a download.
    suspend fun expandedItem(itemId: String): JSONObject =
        obj(authed("GET", "/api/items/$itemId?expanded=1")) ?: throw AbsError(AbsFailure.SERVER)

    /// Sends a listening session made from files on the phone. ABS answers a bare `OK` with 200; anything
    /// else throws, and the caller keeps the session.
    suspend fun uploadLocalSession(session: JSONObject) {
        authed("POST", "/api/session/local", session)
    }
    /// An authorised GET answered as text, for the browse tree (a 401 refreshes once, as for every call).
    suspend fun get(path: String): String = authed("GET", path, browse = true)

    // ---- streaming

    /// A client for ExoPlayer and the downloads: every request to Audiobookshelf carries the current access token in
    /// a header (never in the address), and a 401 refreshes once and retries once. With the gateway in use the token
    /// is the short-lived one from the Tippani server (kept in memory, renewed a minute before it runs out, one fresh
    /// fetch on a 401); otherwise it is the phone's own, refreshed through [refreshAfter].
    fun streamClient(): OkHttpClient {
        fun host() = serverUrl()?.toHttpUrlOrNull()?.host
        fun isAbs(url: okhttp3.HttpUrl): Boolean {
            val abs = serverUrl()?.toHttpUrlOrNull() ?: return false
            return url.host == abs.host && url.port == abs.port
        }
        return client.newBuilder()
            .readTimeout(30, TimeUnit.SECONDS)
            .addInterceptor(Interceptor { chain ->
                val req = chain.request()
                val gw = gateway
                if (gw != null && gw.usableCached()) {
                    // host and port: the Tippani server may be on the same machine as Audiobookshelf
                    if (!isAbs(req.url) || req.header("Authorization") != null) return@Interceptor chain.proceed(req)
                    val t = try {
                        runBlocking { gw.token() }
                    } catch (e: AbsError) {
                        // No token to give: the request goes out as it is, and Audiobookshelf answers it.
                        return@Interceptor chain.proceed(req)
                    }
                    return@Interceptor chain.proceed(req.newBuilder().header("Authorization", "Bearer ${t.accessToken}").build())
                }
                val c = connection()
                if (c != null && req.url.host == host() && req.header("Authorization") == null) {
                    chain.proceed(req.newBuilder().header("Authorization", "Bearer ${c.tokens.access}").build())
                } else {
                    chain.proceed(req)
                }
            })
            .authenticator(object : Authenticator {
                override fun authenticate(route: Route?, response: Response): okhttp3.Request? {
                    if (response.request.url.host != host()) return null
                    if (response.priorResponse != null) return null
                    val used = response.request.header("Authorization")?.removePrefix("Bearer ") ?: return null
                    val gw = gateway
                    if (gw != null && gw.usableCached()) {
                        if (!isAbs(response.request.url)) return null
                        val fresh = try {
                            runBlocking { gw.token(stale = used) }
                        } catch (e: AbsError) {
                            return null
                        }
                        return response.request.newBuilder().header("Authorization", "Bearer ${fresh.accessToken}").build()
                    }
                    val fresh = try {
                        runBlocking { refreshAfter(used) }
                    } catch (e: AbsError) {
                        return null
                    }
                    return response.request.newBuilder().header("Authorization", "Bearer ${fresh.access}").build()
                }
            })
            .build()
    }

    companion object {
        val MIME_TYPES = listOf("audio/flac", "audio/mpeg", "audio/mp4", "audio/ogg", "audio/aac", "audio/x-m4a", "audio/webm", "audio/opus")

        fun parsePlay(j: JSONObject): AbsPlay {
            val chapters = ArrayList<Chapter>()
            j.optJSONArray("chapters")?.let { a ->
                for (i in 0 until a.length()) {
                    val c = a.optJSONObject(i) ?: continue
                    chapters.add(Chapter(c.optString("title"), c.optDouble("start", 0.0), c.optDouble("end", 0.0)))
                }
            }
            val tracks = ArrayList<AbsTrackInfo>()
            j.optJSONArray("audioTracks")?.let { a ->
                for (i in 0 until a.length()) {
                    val t = a.optJSONObject(i) ?: continue
                    tracks.add(
                        AbsTrackInfo(
                            t.optInt("index", i), t.optString("contentUrl"), t.optString("mimeType"),
                            t.optDouble("startOffset", 0.0), t.optDouble("duration", 0.0),
                        ),
                    )
                }
            }
            tracks.sortBy { it.offset }
            // ABS: 0 direct play, 1 direct stream, 2 transcode, 3 local.
            val method = when (j.optInt("playMethod", 0)) {
                2 -> "transcode"
                3 -> "local"
                else -> "direct"
            }
            val meta = j.optJSONObject("mediaMetadata")
            return AbsPlay(
                isbn = meta?.optString("isbn").orEmpty().let { if (it == "null") "" else it },
                asin = meta?.optString("asin").orEmpty().let { if (it == "null") "" else it },
                language = meta?.optString("language").orEmpty().let { if (it == "null") "" else it },
                sessionId = j.optString("id"),
                itemId = j.optString("libraryItemId"),
                startTime = j.optDouble("startTime", 0.0),
                duration = j.optDouble("duration", 0.0),
                playMethod = method,
                chapters = chapters,
                tracks = tracks,
            )
        }
    }
}
