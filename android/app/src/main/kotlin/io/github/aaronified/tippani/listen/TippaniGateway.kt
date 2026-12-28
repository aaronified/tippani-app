package io.github.aaronified.tippani.listen

import io.github.aaronified.tippani.ServerLink
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.IOException
import java.time.Instant
import java.util.concurrent.TimeUnit

/// The short-lived Audiobookshelf token the Tippani server hands out for the bytes (`GET /api/integrations/abs/token`).
/// Kept in memory only. [expiresAtMs] is null when the server could not tell.
/// Why the gateway is, or is not, in use.
enum class GatewayReason { OK, TIPPANI_UNREACHABLE, ABS_UNREACHABLE, NOT_SET_UP }

class GatewayToken(val address: String, val accessToken: String, val expiresAtMs: Long?) {
    /// Whether to ask for a new one: it has run out or has under a minute left.
    fun needsRefresh(nowMs: Long): Boolean = expiresAtMs != null && expiresAtMs - nowMs < MINUTE_MS

    fun expired(nowMs: Long): Boolean = expiresAtMs != null && expiresAtMs <= nowMs

    companion object {
        const val MINUTE_MS = 60_000L
    }
}

/// The native client for the Tippani server's Audiobookshelf gateway (server ADR-0938/0939, app ADR-0047, ADR-0056).
///
/// The server holds the Audiobookshelf sign-in. Control calls go to `ANY /api/integrations/abs/api/...` with the
/// device token as `Authorization: Bearer`, and the answer is Audiobookshelf's own JSON. Audio, downloads and covers
/// still go to Audiobookshelf itself, with the short-lived token from [token].
///
/// The gateway is used only when [usable]: the link is set, the server lists the `abs-gateway` feature, and
/// `GET /api/integrations/abs` says connected, not `needs_login` and not offline. The answer is kept for
/// [decisionTtlMs] (a failed read for the shorter [failedDecisionTtlMs]). There are no retries here: a failed call is
/// one failure, and the caller (the player, the browse tree, the local-session queue) already knows what to do with it.
///
/// The phone's own Audiobookshelf tokens never reach this class. Nothing here logs a token, an address or a body.
class TippaniGateway(
    private val link: () -> ServerLink?,
    baseClient: OkHttpClient = OkHttpClient(),
    private val now: () -> Long = System::currentTimeMillis,
    private val decisionTtlMs: Long = 60_000,
    private val failedDecisionTtlMs: Long = 15_000,
    /// A forced re-read (after a 409) is not made again within this time of the last one.
    private val minReadGapMs: Long = 5_000,
) {
    private val client: OkHttpClient = baseClient.newBuilder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(25, TimeUnit.SECONDS)
        .writeTimeout(20, TimeUnit.SECONDS)
        .build()

    /// Reading the choice must not hang a browse call when the server is down.
    private val probeClient: OkHttpClient = client.newBuilder()
        .connectTimeout(3, TimeUnit.SECONDS)
        .readTimeout(8, TimeUnit.SECONDS)
        .callTimeout(8, TimeUnit.SECONDS)
        .build()

    /// For a browse call from Android Auto (ADR-0084): a listing that does not answer in a few seconds is not worth holding the car
    /// for. Only the browse path uses it; the player, the downloads and every control call keep the longer limits above.
    private val browseClient: OkHttpClient = client.newBuilder()
        .connectTimeout(3, TimeUnit.SECONDS)
        .readTimeout(8, TimeUnit.SECONDS)
        .callTimeout(12, TimeUnit.SECONDS)
        .build()

    private val json = "application/json".toMediaType()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val decisionLock = Mutex()
    private val tokenLock = Mutex()

    @Volatile
    private var decision: Decision? = null

    @Volatile
    private var kept: GatewayToken? = null

    @Volatile
    private var featureSeenFor: ServerLink? = null

    @Volatile
    private var refreshing = false

    private class Decision(
        val use: Boolean,
        val address: String?,
        val at: Long,
        val forLink: ServerLink,
        val ttl: Long,
        val reason: GatewayReason,
    ) {
        @Volatile
        var invalidated = false
    }

    /// Whether `setServer` has been called and not cleared.
    fun configured(): Boolean = link() != null

    /// Forgets the choice and the token (the link changed or was cleared).
    fun reset() {
        decision = null
        kept = null
        featureSeenFor = null
    }

    /// The last choice, with no request. False when there is no link or none has been made for this link. When the
    /// choice is old a quiet re-read starts, and the old choice stands meanwhile: a player in the middle of a book
    /// must not wait on a server that may be down.
    fun usableCached(): Boolean {
        val l = link() ?: return false
        val d = decision
        if (d == null || d.forLink != l) return false
        if (stale(d, l) && !refreshing) {
            refreshing = true
            scope.launch {
                try {
                    usable()
                } finally {
                    refreshing = false
                }
            }
        }
        return d.use
    }

    /// Why the gateway is not usable, from the same read as [usable]: the Tippani server did not answer, it answered
    /// that Audiobookshelf is offline, or Audiobookshelf is simply not set up through it. [GatewayReason.OK] when usable.
    suspend fun reason(): GatewayReason {
        if (link() == null) return GatewayReason.NOT_SET_UP
        usable()
        return decision?.reason ?: GatewayReason.NOT_SET_UP
    }

    /// The reason as last read, with no request and no waiting: null when no choice has been made for this link. Android Auto uses it to
    /// decide what to show at once; an old reading is still the best thing known (ADR-0084).
    fun reasonCached(): GatewayReason? {
        val l = link() ?: return GatewayReason.NOT_SET_UP
        val d = decision ?: return null
        return if (d.forLink == l) d.reason else null
    }

    /// Where Audiobookshelf is, as the server last said (the status, or a token).
    fun address(): String? = kept?.address?.ifEmpty { null } ?: decision?.takeIf { it.use }?.address

    private fun stale(d: Decision, l: ServerLink): Boolean {
        if (d.forLink != l) return true
        val age = now() - d.at
        if (d.invalidated) return age >= minReadGapMs
        return age >= d.ttl
    }

    /// Whether control calls go through the server now. Reads the choice when there is none or it is old; two
    /// callers at once share one read. Any failure to read is "no": the direct path.
    suspend fun usable(): Boolean {
        val l = link() ?: return false
        decision?.let { if (it.forLink == l && !stale(it, l)) return it.use }
        return decisionLock.withLock {
            val l2 = link() ?: return@withLock false
            decision?.let { if (it.forLink == l2 && !stale(it, l2)) return@withLock it.use }
            val d = read(l2)
            // the link may have changed while the read was in flight: keep the answer only for the link it was made for
            if (link() == l2) decision = d
            if (!d.use) kept = null
            d.use
        }
    }

    private suspend fun read(l: ServerLink): Decision {
        var use = false
        var address: String? = null
        var reason = GatewayReason.NOT_SET_UP
        try {
            if (hasFeature(l)) {
                val body = probe(l, "/api/integrations/abs")
                val j = JSONObject(body)
                use = j.optBoolean("connected") && !j.optBoolean("needs_login") && !j.optBoolean("offline")
                address = j.optString("address").trim().trimEnd('/').ifEmpty { null }
                reason = when {
                    use -> GatewayReason.OK
                    j.optBoolean("offline") -> GatewayReason.ABS_UNREACHABLE
                    else -> GatewayReason.NOT_SET_UP
                }
            }
        } catch (e: Exception) {
            use = false
            reason = GatewayReason.TIPPANI_UNREACHABLE
        }
        return Decision(use, if (use) address else null, now(), l, if (use) decisionTtlMs else failedDecisionTtlMs, reason)
    }

    private suspend fun hasFeature(l: ServerLink): Boolean {
        if (featureSeenFor == l) return true
        val req = Request.Builder().url(l.address + "/api/capabilities").get().build()
        val body = withContext(Dispatchers.IO) {
            probeClient.newCall(req).execute().use { r ->
                if (r.code != 200) throw IOException("capabilities")
                r.body?.string().orEmpty()
            }
        }
        val features = JSONObject(body).optJSONArray("features") ?: return false
        for (i in 0 until features.length()) {
            if (features.optString(i) == FEATURE) {
                featureSeenFor = l
                return true
            }
        }
        return false
    }

    private suspend fun probe(l: ServerLink, path: String): String {
        val req = Request.Builder().url(l.address + path).header("Authorization", "Bearer ${l.token}").get().build()
        return withContext(Dispatchers.IO) {
            probeClient.newCall(req).execute().use { r ->
                if (r.code != 200) throw IOException("status ${r.code}")
                r.body?.string().orEmpty()
            }
        }
    }

    /// The phone's network changed: a "not in use" answer was about the old one and is forgotten, so the next caller asks;
    /// a good one is read again but stands meanwhile, for a player in the middle of a book.
    fun networkChanged() {
        val d = decision ?: return
        if (d.use) d.invalidated = true else decision = null
    }

    /// The choice is stale: the server said 409 or 401, so read it again (not more often than [minReadGapMs]).
    fun invalidate() {
        decision?.invalidated = true
    }

    // ---- control calls

    /// One control call. [absPath] is the Audiobookshelf path with its query, as AbsNet already builds it
    /// (`/api/items/x/play`, `/api/items/x?expanded=1`); it goes to `/api/integrations/abs<absPath>`. Returns the
    /// body text (Audiobookshelf's JSON, or a bare `OK`). Throws [AbsError] only.
    suspend fun relay(method: String, absPath: String, body: JSONObject?, browse: Boolean = false): String {
        val l = link() ?: throw AbsError(AbsFailure.UNAUTHORISED)
        val rb = if (body != null) body.toString().toRequestBody(json) else if (method == "POST" || method == "PUT" || method == "PATCH") ByteArray(0).toRequestBody(null) else null
        val req = try {
            Request.Builder()
                .url(l.address + "/api/integrations/abs" + absPath)
                .header("Authorization", "Bearer ${l.token}")
                .method(method, rb)
                .build()
        } catch (e: IllegalArgumentException) {
            throw AbsError(AbsFailure.OTHER)
        }
        return exchange(req, browse)
    }

    /// A short-lived Audiobookshelf token with at least a minute left. [stale] is the token that was just refused
    /// by Audiobookshelf: when the kept token is already another one, it is returned with no request, so two
    /// refused requests cause one fetch. Throws [AbsError] only. When a fetch fails and the kept token has not run
    /// out yet, that token is returned, so a server that is down for a moment does not stop audio already flowing.
    suspend fun token(stale: String? = null): GatewayToken = tokenLock.withLock {
        val k = kept
        if (k != null) {
            if (stale != null) {
                if (k.accessToken != stale) return@withLock k
            } else if (!k.needsRefresh(now())) {
                return@withLock k
            }
        }
        val l = link() ?: throw AbsError(AbsFailure.UNAUTHORISED)
        val fresh = try {
            val body = exchange(Request.Builder().url(l.address + "/api/integrations/abs/token").header("Authorization", "Bearer ${l.token}").get().build())
            parseToken(body)
        } catch (e: AbsError) {
            if (stale == null && k != null && !k.expired(now())) return@withLock k
            throw e
        }
        if (link() == l) kept = fresh
        fresh
    }

    /// The token as kept, with no request, or null.
    fun keptToken(): GatewayToken? = kept

    private fun parseToken(body: String): GatewayToken {
        val j = try {
            JSONObject(body)
        } catch (e: Exception) {
            throw AbsError(AbsFailure.SERVER)
        }
        val access = j.optString("access_token")
        if (access.isEmpty()) throw AbsError(AbsFailure.SERVER)
        val at = j.optString("expires_at").let {
            if (it.isEmpty()) null else try {
                Instant.parse(it).toEpochMilli()
            } catch (e: Exception) {
                null
            }
        }
        return GatewayToken(j.optString("address").trim().trimEnd('/'), access, at)
    }

    private suspend fun exchange(req: Request, browse: Boolean = false): String {
        return try {
            val (status, text) = withContext(Dispatchers.IO) {
                (if (browse) browseClient else client).newCall(req).execute().use { r -> r.code to r.body?.string().orEmpty() }
            }
            if (status in 200..299) return text
            val words = wordsOf(text)
            when (status) {
                // 409: Audiobookshelf is not connected, or needs the password again. 401: the server no longer
                // knows this device. Both are "sign in again" to every caller, and the choice is read again.
                409, 401 -> {
                    invalidate()
                    throw AbsError(AbsFailure.UNAUTHORISED, status, words)
                }
                403 -> throw AbsError(AbsFailure.OTHER, status, words)
                // 404 and 405 stay SERVER with their status: the bookmark PATCH fallback keys on them.
                else -> throw AbsError(AbsFailure.SERVER, status, words)
            }
        } catch (e: IOException) {
            throw AbsError(AbsFailure.NETWORK)
        }
    }

    /// The server's plain words: its errors are `{"error": "..."}`. Never a body that is not that.
    private fun wordsOf(text: String): String = try {
        JSONObject(text).optString("error").take(300)
    } catch (e: Exception) {
        ""
    }

    companion object {
        const val FEATURE = "abs-gateway"
    }
}
