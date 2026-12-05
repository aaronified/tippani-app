package io.github.aaronified.tippani.listen

import io.github.aaronified.tippani.ServerLink
import kotlinx.coroutines.runBlocking
import okhttp3.Request
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.time.Instant
import java.util.concurrent.atomic.AtomicLong

private class Mem(var json: String?) : ConnectionStore {
    override fun read(): String? = json
    override fun write(json: String) {
        this.json = json
    }
}

/// The Tippani server stand-in (capabilities, status, token, gateway) and an Audiobookshelf stand-in, both real
/// sockets, so a test sees exactly which request went where and with which credential.
class TippaniGatewayTest {
    private lateinit var tippani: MockWebServer
    private lateinit var abs: MockWebServer
    private val clock = AtomicLong(1_700_000_000_000L)

    // what the Tippani stand-in answers
    @Volatile var features = """["abs-gateway"]"""
    @Volatile var statusCode = 200
    @Volatile var connected = true
    @Volatile var needsLogin = false
    @Volatile var offline = false
    @Volatile var gatewayReply: (RecordedRequest) -> MockResponse = { MockResponse().setBody("""{"ok":true}""") }
    @Volatile var tokenIssue = 0
    @Volatile var tokenFails = false
    @Volatile var tokenLifeMs = 10 * 60_000L

    private class Seen(val method: String, val path: String, val auth: String, val body: String)

    private val tippaniSeen = java.util.Collections.synchronizedList(ArrayList<Seen>())
    private val absSeen = java.util.Collections.synchronizedList(ArrayList<Seen>())
    @Volatile var absAnswer: (RecordedRequest) -> MockResponse = { MockResponse().setBody("bytes") }

    private fun record(list: MutableList<Seen>, r: RecordedRequest) {
        list.add(Seen(r.method ?: "", r.path ?: "", r.getHeader("Authorization") ?: "", r.body.readUtf8()))
    }

    private fun absUrl() = abs.url("/").toString().trimEnd('/')
    private fun tippaniUrl() = tippani.url("/").toString().trimEnd('/')

    @Before
    fun start() {
        tippani = MockWebServer().also { it.start() }
        abs = MockWebServer().also { it.start() }
        tippani.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                record(tippaniSeen, request)
                val path = request.path ?: ""
                return when {
                    path == "/api/capabilities" -> MockResponse().setBody("""{"api_revision":15,"features":$features}""")
                    path == "/api/integrations/abs" -> if (statusCode != 200) MockResponse().setResponseCode(statusCode) else MockResponse().setBody(
                        JSONObject().put("connected", connected).put("needs_login", needsLogin).put("offline", offline).put("address", absUrl()).toString(),
                    )
                    path == "/api/integrations/abs/token" -> {
                        if (tokenFails) return MockResponse().setResponseCode(502).setBody("""{"error":"Audiobookshelf did not answer."}""")
                        tokenIssue++
                        MockResponse().setBody(
                            JSONObject().put("address", absUrl()).put("access_token", "abs-short-$tokenIssue")
                                .put("expires_at", Instant.ofEpochMilli(clock.get() + tokenLifeMs).toString()).toString(),
                        )
                    }
                    path.startsWith("/api/integrations/abs/api/") -> gatewayReply(request)
                    else -> MockResponse().setResponseCode(404)
                }
            }
        }
        abs.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                record(absSeen, request)
                return absAnswer(request)
            }
        }
    }

    @After
    fun stop() {
        tippani.shutdown()
        abs.shutdown()
    }

    private fun gateway(link: ServerLink? = ServerLink(tippaniUrl(), "dev-token")) =
        TippaniGateway({ link }, now = { clock.get() })

    private fun phoneAbsConnection() = JSONObject().put("serverUrl", absUrl())
        .put("tokens", JSONObject().put("access", "phone-abs-secret").put("refresh", "phone-refresh-secret").put("userId", "u").put("username", "n").put("isRoot", false))
        .toString()

    private fun net(gw: TippaniGateway? = gateway(), phone: String? = phoneAbsConnection()) = AbsNet(Mem(phone), gateway = gw)

    private fun relayed() = tippaniSeen.filter { it.path.startsWith("/api/integrations/abs/api/") }

    private fun failure(block: suspend () -> Unit): AbsError {
        try {
            runBlocking { block() }
        } catch (e: AbsError) {
            return e
        }
        fail("expected an AbsError")
        throw IllegalStateException()
    }

    // ---- path mapping, one assert per call

    @Test
    fun everyControlCallGoesToTheGatewayWithTheSamePathAndTheDeviceToken() {
        val n = net()
        gatewayReply = { r ->
            val p = r.path ?: ""
            when {
                p.endsWith("/play") -> MockResponse().setBody("""{"id":"s1","libraryItemId":"it1","audioTracks":[]}""")
                p.endsWith("/api/me") -> MockResponse().setBody("""{"bookmarks":[{"libraryItemId":"it1","time":7,"title":"t","createdAt":1}]}""")
                p.contains("expanded=1") -> MockResponse().setBody("""{"id":"it1"}""")
                else -> MockResponse().setBody("OK")
            }
        }
        runBlocking {
            n.openPlaySession("it1", "dev")
            n.sync("s1", 10.0, 2.0, 100.0)
            n.close("s1", 11.0, 1.0)
            n.createBookmark("it1", 5, "title")
            n.updateBookmarkTitle("it1", 5, "again")
            assertEquals(7, n.bookmarks("it1").single().time)
            n.expandedItem("it1")
            n.uploadLocalSession(JSONObject().put("id", "l1"))
            n.get("/api/libraries/lib1/items?limit=50&page=1&sort=media.metadata.title")
        }
        val got = relayed().map { "${it.method} ${it.path.removePrefix("/api/integrations/abs")}" }
        assertEquals(
            listOf(
                "POST /api/items/it1/play",
                "POST /api/session/s1/sync",
                "POST /api/session/s1/close",
                "POST /api/me/item/it1/bookmark",
                "PATCH /api/me/item/it1/bookmark",
                "GET /api/me",
                "GET /api/items/it1?expanded=1",
                "POST /api/session/local",
                "GET /api/libraries/lib1/items?limit=50&page=1&sort=media.metadata.title",
            ),
            got,
        )
        assertTrue(relayed().all { it.auth == "Bearer dev-token" })
        // the body goes through unchanged
        assertEquals(5, JSONObject(relayed()[3].body).getInt("time"))
        assertEquals("dev", JSONObject(relayed()[0].body).getJSONObject("deviceInfo").getString("deviceId"))
        // nothing went to Audiobookshelf, and the phone's own tokens never reached the Tippani server
        assertEquals(0, absSeen.size)
        assertTrue(tippaniSeen.none { it.auth.contains("phone-abs-secret") || it.body.contains("phone-abs-secret") || it.body.contains("phone-refresh-secret") })
    }

    @Test
    fun theBookmarkPatchFallbackStillWorksThroughTheGateway() {
        gatewayReply = { r -> if (r.method == "PATCH") MockResponse().setResponseCode(404) else MockResponse().setBody("OK") }
        runBlocking { net().updateBookmarkTitle("it1", 5, "again") }
        assertEquals(
            listOf("PATCH", "DELETE", "POST"),
            relayed().map { it.method },
        )
        assertTrue(relayed()[1].path.endsWith("/api/me/item/it1/bookmark/5"))
    }

    // ---- errors

    @Test
    fun a409IsNotConnectedOrNeedsSignInAndKeepsTheServersWords() {
        gatewayReply = { MockResponse().setResponseCode(409).setBody("""{"error":"Audiobookshelf needs the password again."}""") }
        val e = failure { net().sync("s1", 1.0, 1.0, 2.0) }
        assertEquals(AbsFailure.UNAUTHORISED, e.failure)
        assertEquals(409, e.status)
        assertEquals("Audiobookshelf needs the password again.", e.detail)
    }

    @Test
    fun serverFailuresAreServerNotSignIn() {
        for (code in listOf(500, 502, 503, 404)) {
            gatewayReply = { MockResponse().setResponseCode(code).setBody("""{"error":"words"}""") }
            val e = failure { net().get("/api/me") }
            assertEquals("code $code", AbsFailure.SERVER, e.failure)
            assertEquals(code, e.status)
        }
    }

    @Test
    fun aRefusedDeviceTokenIsSignInAndAForbiddenOneIsOther() {
        gatewayReply = { MockResponse().setResponseCode(401).setBody("""{"error":"no"}""") }
        assertEquals(AbsFailure.UNAUTHORISED, failure { net().get("/api/me") }.failure)
        gatewayReply = { MockResponse().setResponseCode(403) }
        assertEquals(AbsFailure.OTHER, failure { net().get("/api/me") }.failure)
    }

    @Test
    fun aServerThatIsDownMidSessionIsANetworkErrorAndNothingElse() {
        val n = net()
        runBlocking { n.get("/api/me") }
        tippani.shutdown()
        // the decision is still kept, so this is a gateway call that cannot connect: one failure, no retry storm
        val e = failure { n.sync("s1", 1.0, 1.0, 2.0) }
        assertEquals(AbsFailure.NETWORK, e.failure)
        val f = failure { n.close("s1", 1.0, 1.0) }
        assertEquals(AbsFailure.NETWORK, f.failure)
        assertEquals(0, absSeen.size)
    }

    @Test
    fun a409MakesTheNextCallReadTheChoiceAgainButNotWithinTheGap() {
        val n = net()
        runBlocking { n.get("/api/me") }
        assertEquals(1, tippaniSeen.count { it.path == "/api/integrations/abs" })
        gatewayReply = { MockResponse().setResponseCode(409).setBody("""{"error":"x"}""") }
        failure { n.get("/api/me") }
        // within the gap: no new read, the gateway is asked again (and says 409 again)
        failure { n.get("/api/me") }
        assertEquals(1, tippaniSeen.count { it.path == "/api/integrations/abs" })
        // after the gap the status is read; it now says the password is needed, so the direct path is used
        clock.addAndGet(6_000)
        needsLogin = true
        absAnswer = { MockResponse().setBody("""{"bookmarks":[]}""") }
        runBlocking { n.get("/api/me") }
        assertEquals(2, tippaniSeen.count { it.path == "/api/integrations/abs" })
        assertEquals("Bearer phone-abs-secret", absSeen.last().auth)
    }

    // ---- selection and fallback

    private fun assertDirect(n: AbsNet) {
        absAnswer = { MockResponse().setBody("""{"bookmarks":[]}""") }
        val before = relayed().size
        runBlocking { n.get("/api/me") }
        assertEquals("no relay to the server", before, relayed().size)
        assertEquals("Bearer phone-abs-secret", absSeen.last().auth)
        assertEquals("/api/me", absSeen.last().path)
    }

    @Test
    fun noFeatureMeansTheDirectPath() {
        features = """["something-else"]"""
        assertDirect(net())
    }

    @Test
    fun notConnectedNeedsLoginOrOfflineMeanTheDirectPath() {
        connected = false
        assertDirect(net())
        connected = true
        needsLogin = true
        assertDirect(net())
        needsLogin = false
        offline = true
        assertDirect(net())
    }

    @Test
    fun theReasonTellsWhoCannotBeReached() = runBlocking {
        assertEquals(GatewayReason.OK, net().gatewayReason())
        offline = true
        assertEquals(GatewayReason.ABS_UNREACHABLE, net().gatewayReason())
        offline = false
        connected = false
        assertEquals(GatewayReason.NOT_SET_UP, net().gatewayReason())
        connected = true
        statusCode = 500
        assertEquals(GatewayReason.TIPPANI_UNREACHABLE, net().gatewayReason())
        assertEquals(GatewayReason.NOT_SET_UP, net(gw = null).gatewayReason())
    }

    @Test
    fun aStatusThatFailsMeansTheDirectPathAndIsNotAskedForAgainAtOnce() {
        statusCode = 500
        val n = net()
        assertDirect(n)
        assertDirect(n)
        assertEquals(1, tippaniSeen.count { it.path == "/api/integrations/abs" })
        // the failed read is kept briefly; once it is over and the server is well again the gateway is used
        statusCode = 200
        clock.addAndGet(16_000)
        runBlocking { n.get("/api/me") }
        assertEquals(1, relayed().size)
    }

    @Test
    fun noSetServerMeansTheDirectPathAndNoRequestToTheTippaniServer() {
        assertDirect(net(gw = gateway(link = null)))
        assertEquals(0, tippaniSeen.size)
    }

    @Test
    fun anUnreachableTippaniServerMeansTheDirectPath() {
        val dead = ServerLink("http://127.0.0.1:1", "dev-token")
        assertDirect(net(gw = gateway(link = dead)))
    }

    @Test
    fun theChoiceIsKeptThenReadAgain() {
        val n = net()
        runBlocking {
            n.get("/api/me")
            n.get("/api/me")
            n.get("/api/me")
        }
        assertEquals(1, tippaniSeen.count { it.path == "/api/capabilities" })
        assertEquals(1, tippaniSeen.count { it.path == "/api/integrations/abs" })
        clock.addAndGet(61_000)
        runBlocking { n.get("/api/me") }
        assertEquals(2, tippaniSeen.count { it.path == "/api/integrations/abs" })
        // the feature is not asked for again once seen for this link
        assertEquals(1, tippaniSeen.count { it.path == "/api/capabilities" })
    }

    @Test
    fun aClearedLinkStopsTheGatewayAtOnce() {
        var link: ServerLink? = ServerLink(tippaniUrl(), "dev-token")
        val gw = TippaniGateway({ link }, now = { clock.get() })
        val n = AbsNet(Mem(phoneAbsConnection()), gateway = gw)
        runBlocking { n.get("/api/me") }
        assertTrue(gw.usableCached())
        link = null
        assertFalse(gw.usableCached())
        assertFalse(runBlocking { gw.usable() })
    }

    // ---- the short-lived token

    @Test
    fun theTokenIsKeptUntilAMinuteBeforeItRunsOutThenFetchedAgain() {
        val gw = gateway()
        runBlocking {
            assertEquals("abs-short-1", gw.token().accessToken)
            assertEquals("abs-short-1", gw.token().accessToken)
            clock.addAndGet(8 * 60_000L) // 2 minutes left
            assertEquals("abs-short-1", gw.token().accessToken)
            clock.addAndGet(60_000L + 1_000L) // under a minute left
            assertEquals("abs-short-2", gw.token().accessToken)
        }
        assertEquals(2, tippaniSeen.count { it.path == "/api/integrations/abs/token" })
        assertTrue(tippaniSeen.all { it.auth == "Bearer dev-token" || it.path == "/api/capabilities" })
    }

    @Test
    fun aRefusedTokenIsReplacedOnceAndTwoRefusalsOfTheSameTokenFetchOnce() {
        val gw = gateway()
        runBlocking {
            val first = gw.token().accessToken
            val a = gw.token(stale = first).accessToken
            val b = gw.token(stale = first).accessToken
            assertEquals("abs-short-2", a)
            assertEquals("abs-short-2", b)
        }
        assertEquals(2, tippaniSeen.count { it.path == "/api/integrations/abs/token" })
    }

    @Test
    fun aFailedFetchKeepsUsingATokenThatHasNotRunOut() {
        val gw = gateway()
        runBlocking { gw.token() }
        clock.addAndGet(9 * 60_000L + 30_000L) // 30 seconds left: due for a new one
        tokenFails = true
        assertEquals("abs-short-1", runBlocking { gw.token().accessToken })
        clock.addAndGet(60_000L) // now it has run out
        assertEquals(AbsFailure.SERVER, failure { gw.token() }.failure)
    }

    @Test
    fun noTokenAtAllIsAnAbsError() {
        tokenFails = true
        val e = failure { gateway().token() }
        assertEquals(AbsFailure.SERVER, e.failure)
        assertEquals("Audiobookshelf did not answer.", e.detail)
    }

    @Test
    fun aTokenAnswerWithNoTokenIsAServerError() {
        tippani.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) = MockResponse().setBody("""{"address":"x"}""")
        }
        assertEquals(AbsFailure.SERVER, failure { gateway().token() }.failure)
    }

    // ---- bytes: ExoPlayer and downloads

    private fun get(client: okhttp3.OkHttpClient, path: String): Int =
        client.newCall(Request.Builder().url(absUrl() + path).build()).execute().use { it.code }

    @Test
    fun audioGoesToAudiobookshelfWithTheShortLivedTokenAndNotThePhonesOwn() {
        val n = net()
        runBlocking { n.get("/api/me") } // the choice is made and the address is known
        val client = n.streamClient()
        assertEquals(200, get(client, "/audio/1.m4b"))
        assertEquals("Bearer abs-short-1", absSeen.last().auth)
        assertEquals("/audio/1.m4b", absSeen.last().path)
        // no token in the address, and nothing from the stream went to the Tippani server
        assertFalse(absSeen.any { it.path.contains("abs-short") })
        assertEquals(0, tippaniSeen.count { it.path.startsWith("/audio") })
        assertTrue(absSeen.none { it.auth.contains("phone-abs-secret") })
        // the phone's own refresh was never used
        assertTrue(absSeen.none { it.path == "/auth/refresh" })
    }

    @Test
    fun aRefusedStreamTokenIsReplacedOnceAndThenTheRefusalStands() {
        val n = net()
        runBlocking { n.get("/api/me") }
        val client = n.streamClient()
        absAnswer = { r -> if (r.getHeader("Authorization") == "Bearer abs-short-2") MockResponse().setBody("ok") else MockResponse().setResponseCode(401) }
        assertEquals(200, get(client, "/audio/1.m4b"))
        assertEquals(listOf("Bearer abs-short-1", "Bearer abs-short-2"), absSeen.map { it.auth })
        // refused whatever the token: one refresh and one retry, then the 401 stands (no loop)
        absSeen.clear()
        absAnswer = { MockResponse().setResponseCode(401) }
        assertEquals(401, get(client, "/audio/2.m4b"))
        assertEquals(2, absSeen.size)
    }

    @Test
    fun withoutTheGatewayTheStreamUsesThePhonesOwnToken() {
        features = "[]"
        val n = net()
        runBlocking { assertFalse(n.viaGateway()) }
        assertEquals(200, get(n.streamClient(), "/audio/1.m4b"))
        assertEquals("Bearer phone-abs-secret", absSeen.last().auth)
        assertEquals(0, tippaniSeen.count { it.path == "/api/integrations/abs/token" })
    }

    @Test
    fun theAudiobookshelfAddressIsTheOneTheServerGave() {
        val n = net(phone = null)
        runBlocking { assertTrue(n.viaGateway()) }
        assertEquals(absUrl(), n.serverUrl())
    }
}
