package io.github.aaronified.tippani.listen

import io.github.aaronified.tippani.ServerLink
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import okhttp3.mockwebserver.SocketPolicy
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.util.Collections

private class BrowseMemoryStore(var json: String?) : ConnectionStore {
    override fun read(): String? = json
    override fun write(json: String) {
        this.json = json
    }
}

private object EnglishLabels : BrowseLabels {
    override val root = "Tippani"
    override val tabDownloads = "Downloads"
    override val tabLibrary = "Library"
    override val signIn = "Sign in on your phone"
    override val unreachable = "Can't reach Audiobookshelf"
    override val unreachableHint = "Check the phone's connection"
    override val noSignal = "No signal"
    override val tippaniUnreachable = "Can't reach your Tippani server"
    override val absUnreachable = "Your Tippani server can't reach Audiobookshelf"
    override fun booksRange(from: Int, to: Int) = "Books $from to $to"
}

class BrowseTreeTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private lateinit var server: MockWebServer
    private val routes = Collections.synchronizedMap(HashMap<String, String>())
    private val requests = Collections.synchronizedList(ArrayList<String>())
    private var validToken = "tok"
    private var refreshes = 0
    private var clock = 1_000L
    private var account: String? = "acct"
    private lateinit var vault: BrowseMemoryStore
    private lateinit var cache: BrowseCache
    private var downloads: DownloadedBooksSource = NoDownloads
    private var online = true

    private fun connection(access: String) = JSONObject()
        .put("serverUrl", server.url("/").toString().trimEnd('/'))
        .put("tokens", JSONObject().put("access", access).put("refresh", "ref"))
        .toString()

    @Before
    fun start() {
        server = MockWebServer()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val full = request.path ?: ""
                val path = full.substringBefore('?')
                if (path == "/auth/refresh") {
                    refreshes++
                    validToken = "fresh"
                    return MockResponse().setBody("""{"user":{"accessToken":"fresh","refreshToken":"ref2"}}""")
                }
                requests.add(full)
                if (request.getHeader("Authorization") != "Bearer $validToken") return MockResponse().setResponseCode(401)
                val body = routes[path] ?: return MockResponse().setResponseCode(404)
                return MockResponse().setBody(body)
            }
        }
        server.start()
        vault = BrowseMemoryStore(connection("tok"))
        cache = BrowseCache(tmp.newFolder("cache"), now = { clock })
        routes["/api/libraries"] =
            """{"libraries":[{"id":"lib-1","name":"My Books","mediaType":"book"},{"id":"lib-2","name":"Podcasts","mediaType":"podcast"}]}"""
        routes["/api/me"] = """{"mediaProgress":[{"libraryItemId":"li-1","progress":0.25,"isFinished":false},{"libraryItemId":"li-2","isFinished":true}]}"""
    }

    @After
    fun stop() {
        runCatching { server.shutdown() }
    }

    private fun tree() = BrowseTree(
        net = AbsNet(vault),
        account = { account },
        labels = EnglishLabels,
        cache = cache,
        downloads = { downloads },
        lastBook = { Node("li-9", "Last", "Someone", kind = NodeKind.BOOK) },
        online = { online },
        now = { clock },
    )

    private fun item(id: String, title: String, author: String = "An Author", extra: String = "") =
        """{"id":"$id","libraryId":"lib-1","addedAt":${id.filter { it.isDigit() }.ifEmpty { "0" }},"media":{"duration":3600,"metadata":{"title":"$title","authorName":"$author"$extra}}}"""

    private fun titles(nodes: List<Node>) = nodes.map { it.title }

    // ---- shape

    @Test
    fun rootIsTwoTabsDownloadsFirst() = runBlocking {
        val root = tree().children(BrowseIds.ROOT)
        assertEquals(listOf("Downloads", "Library"), titles(root))
        assertEquals(listOf("tab:downloads", "tab:library"), root.map { it.id })
        assertTrue(root.all { it.kind == NodeKind.FOLDER })
        // The root needs no network.
        assertTrue(requests.isEmpty())
    }

    @Test
    fun noAccountTheLibraryIsOnlyTheSignInRow() = runBlocking {
        account = null
        val rows = tree().children(BrowseIds.LIBRARY)
        assertEquals(listOf("Sign in on your phone"), titles(rows))
        assertEquals(NodeKind.INFO, rows[0].kind)
        assertTrue(requests.isEmpty())
    }

    @Test
    fun accountWithEmptyVaultShowsTheSignInRow() = runBlocking {
        vault.json = null
        assertEquals(listOf("Sign in on your phone"), titles(tree().children(BrowseIds.LIBRARY)))
    }

    @Test
    fun aRefusedRefreshShowsTheSignInRow() = runBlocking {
        validToken = "other"
        // The stored access token is refused and there is no refresh token to try.
        vault.json = JSONObject(connection("tok")).also { it.getJSONObject("tokens").put("refresh", "") }.toString()
        assertEquals(listOf("Sign in on your phone"), titles(tree().children(BrowseIds.LIBRARY)))
    }

    @Test
    fun downloadsIsEmptyUntilASourceIsRegistered() = runBlocking {
        assertTrue(tree().children(BrowseIds.DOWNLOADS).isEmpty())
        downloads = object : DownloadedBooksSource {
            override fun books() = listOf(BrowseBook("li-5", "Offline", "Writer", null, 0.5, 100.0))
        }
        val rows = tree().children(BrowseIds.DOWNLOADS)
        assertEquals(listOf("Offline"), titles(rows))
        assertEquals("li-5", rows[0].id)
        assertEquals(NodeKind.BOOK, rows[0].kind)
        assertEquals(0.5, rows[0].progress!!, 0.0)
    }

    // ---- lists

    /// A library's `items` route with [items] in it.
    private fun shelve(lib: String, items: List<String>) {
        routes["/api/libraries/$lib/items"] = """{"total":${items.size},"results":[${items.joinToString(",")}]}"""
    }

    private fun twoBookLibraries() {
        routes["/api/libraries"] = """{"libraries":[{"id":"lib-1","name":"My Books","mediaType":"book"},
            {"id":"lib-2","name":"Podcasts","mediaType":"podcast"},{"id":"lib-3","name":"More","mediaType":"book"}]}"""
    }

    @Test
    fun theLibraryIsOneListOfEveryBookLibraryByTitle() = runBlocking {
        twoBookLibraries()
        shelve("lib-1", listOf(item("li-1", "Zed"), item("li-2", "abe")) + (10..130).map { item("li-$it", "Middle $it") })
        shelve("lib-3", listOf(item("li-3", "Cal")))
        val rows = tree().children(BrowseIds.LIBRARY)
        // Every book, sorted by title whatever the library or the case; no letter folders however long.
        assertEquals(124, rows.size)
        assertEquals(listOf("abe", "Cal", "Middle 10"), titles(rows).take(3))
        assertEquals("Zed", rows.last().title)
        assertTrue(rows.all { it.kind == NodeKind.BOOK })
        assertFalse(requests.any { it.contains("lib-2") })
        assertEquals("An Author", rows[0].subtitle)
        assertEquals(1.0, rows[0].progress!!, 0.0)
        assertEquals(0.25, rows.last().progress!!, 0.0)
        assertTrue(rows[0].artworkUrl!!.endsWith("/api/items/li-2/cover?width=400&format=webp"))
        assertFalse(rows[0].artworkUrl!!.contains("tok"))
    }

    @Test
    fun aLibraryTooLongForOneAnswerGoesOnInRowsAtItsFoot() = runBlocking {
        twoBookLibraries()
        fun name(n: Int) = "Book " + n.toString().padStart(4, '0')
        shelve("lib-1", (1..310).map { item("li-$it", name(it)) })
        shelve("lib-3", (311..620).map { item("li-$it", name(it)) })
        val t = tree()
        val first = t.children(BrowseIds.LIBRARY)
        assertEquals(BrowseTree.PART + 2, first.size)
        val more = first.drop(BrowseTree.PART)
        assertEquals(listOf("Books 251 to 500", "Books 501 to 620"), titles(more))
        assertEquals(listOf(name(251), name(501)), more.map { it.subtitle })
        assertTrue(more.all { it.kind == NodeKind.FOLDER && t.isLibrary(it.id) })
        val all = first.take(BrowseTree.PART) + more.flatMap { t.children(it.id) }
        // Every book once, in order.
        assertEquals((1..620).map { name(it) }, titles(all))
    }

    // ---- paging

    @Test
    fun pagingSlicesTheListing() {
        val all = (1..25).toList()
        assertEquals((1..10).toList(), pageOf(all, 0, 10))
        assertEquals((11..20).toList(), pageOf(all, 1, 10))
        assertEquals((21..25).toList(), pageOf(all, 2, 10))
        assertTrue(pageOf(all, 3, 10).isEmpty())
        assertEquals(all, pageOf(all, 0, Int.MAX_VALUE))
        assertTrue(pageOf(all, 5, Int.MAX_VALUE).isEmpty())
    }

    @Test
    fun pagingDoesNotAskTheServerOncePerPage() = runBlocking {
        shelve("lib-1", listOf(item("li-1", "One")))
        val t = tree()
        t.children(BrowseIds.LIBRARY)
        t.children(BrowseIds.LIBRARY)
        t.children(BrowseIds.LIBRARY)
        assertEquals(1, requests.count { it.startsWith("/api/libraries/lib-1/items") })
    }

    // ---- offline and failure

    @Test
    fun theLibraryIsNeverShownFromAnOldCopy() = runBlocking {
        shelve("lib-1", listOf(item("li-1", "One")))
        val t = tree()
        assertEquals(listOf("One"), titles(t.children(BrowseIds.LIBRARY)))
        // No signal, even a moment later: the books are gone and no request is made.
        online = false
        requests.clear()
        assertEquals(listOf("No signal"), titles(t.children(BrowseIds.LIBRARY)))
        assertTrue(requests.isEmpty())
        // Signal, but the server stops answering.
        online = true
        server.shutdown()
        clock += 60_000
        assertEquals(listOf("Can't reach Audiobookshelf"), titles(t.children(BrowseIds.LIBRARY)))
    }

    @Test
    fun aServerErrorIsAlsoTheReasonRowNotTheOldBooks() = runBlocking {
        shelve("lib-1", listOf(item("li-1", "One")))
        val t = tree()
        t.children(BrowseIds.LIBRARY)
        routes.remove("/api/libraries/lib-1/items")
        clock += 60_000
        assertEquals(listOf("Can't reach Audiobookshelf"), titles(t.children(BrowseIds.LIBRARY)))
    }

    @Test
    fun withNoCopyAFailureIsOneInfoRowNotAnError() = runBlocking {
        server.shutdown()
        val rows = tree().children(BrowseIds.LIBRARY)
        assertEquals(1, rows.size)
        assertEquals(NodeKind.INFO, rows[0].kind)
        assertEquals("Can't reach Audiobookshelf", rows[0].title)
        assertEquals("Check the phone's connection", rows[0].subtitle)
        // The static parts of the tree still answer.
        assertEquals(2, tree().children(BrowseIds.ROOT).size)
    }

    @Test
    fun anotherAccountDoesNotSeeTheCopyOfBooksInProgress() = runBlocking {
        routes["/api/me/items-in-progress"] = """{"libraryItems":[${item("li-1", "Now").dropLast(1)},"progressLastUpdate":5}]}"""
        assertEquals("li-1", tree().bestMatch("")!!.id)
        server.shutdown()
        clock += 3_600_000
        account = "someone-else"
        assertNull(tree().bestMatch(""))
    }

    /// A Tippani server with the Audiobookshelf gateway, whose status answer is [status] and whose library holds one book.
    private fun tippani(status: () -> String) = MockWebServer().also { s ->
        s.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse = when (request.path.orEmpty().substringBefore('?')) {
                "/api/capabilities" -> MockResponse().setBody("""{"features":["abs-gateway"]}""")
                "/api/integrations/abs" -> MockResponse().setBody(status())
                "/api/integrations/abs/api/me" -> MockResponse().setBody("""{"mediaProgress":[]}""")
                "/api/integrations/abs/api/libraries" -> MockResponse().setBody("""{"libraries":[{"id":"lib-1","mediaType":"book"}]}""")
                "/api/integrations/abs/api/libraries/lib-1/items" -> MockResponse().setBody("""{"total":1,"results":[${item("li-1", "Through")}]}""")
                else -> MockResponse().setResponseCode(404)
            }
        }
        s.start()
    }

    private fun through(gateway: TippaniGateway, net: AbsNet = AbsNet(vault, gateway = gateway)) = BrowseTree(
        net = net, account = { account }, labels = EnglishLabels, cache = cache,
        downloads = { downloads }, lastBook = { null }, online = { online }, now = { clock },
    )

    @Test
    fun theLibrarySaysWhichServerCannotBeReached() = runBlocking {
        vault.json = null
        var status = """{"connected":true,"offline":true}"""
        val s = tippani { status }
        val link = ServerLink(s.url("/").toString().trimEnd('/'), "dev-token")
        try {
            val gw = TippaniGateway({ link })
            assertEquals(listOf("Your Tippani server can't reach Audiobookshelf"), titles(through(gw).children(BrowseIds.LIBRARY)))
            status = """{"connected":false}"""
            assertEquals(listOf("Sign in on your phone"), titles(through(TippaniGateway({ link })).children(BrowseIds.LIBRARY)))
            s.shutdown()
            assertEquals(listOf("Can't reach your Tippani server"), titles(through(TippaniGateway({ link })).children(BrowseIds.LIBRARY)))
        } finally {
            runCatching { s.shutdown() }
        }
    }

    @Test
    fun aNetworkChangeMakesTheNextAskTryTheServerAgain() = runBlocking {
        vault.json = null
        var status = """{"connected":true,"offline":true}"""
        val s = tippani { status }
        try {
            val gw = TippaniGateway({ ServerLink(s.url("/").toString().trimEnd('/'), "dev-token") })
            val net = AbsNet(vault, gateway = gw)
            val t = through(gw, net)
            assertEquals(1, t.children(BrowseIds.LIBRARY).count { it.kind == NodeKind.INFO })
            status = """{"connected":true,"address":"${s.url("/").toString().trimEnd('/')}"}"""
            // The "offline" answer is kept for a while, so without the change being heard the row stays.
            assertEquals(1, t.children(BrowseIds.LIBRARY).count { it.kind == NodeKind.INFO })
            net.networkChanged()
            assertEquals(listOf("Through"), titles(t.children(BrowseIds.LIBRARY)))
        } finally {
            runCatching { s.shutdown() }
        }
    }

    @Test
    fun a401RefreshesOnceAndTheListingStillArrives() = runBlocking {
        validToken = "fresh-later"
        shelve("lib-1", listOf(item("li-1", "One")))
        val rows = tree().children(BrowseIds.LIBRARY)
        assertEquals(listOf("One"), titles(rows))
        assertEquals(1, refreshes)
        assertEquals("ref2", JSONObject(vault.json!!).getJSONObject("tokens").getString("refresh"))
    }

    // ---- search

    @Test
    fun searchAnswersBooksOnly() = runBlocking {
        routes["/api/libraries/lib-1/search"] = """{
            "book":[{"libraryItem":${item("li-1", "The Hobbit")},"matchKey":"title"},{"libraryItem":${item("li-2", "Hobbit Tales")}}],
            "series":[{"series":{"id":"ser_1","name":"Hobbit Saga"},"books":[${item("li-1", "The Hobbit")}]}],
            "authors":[{"id":"x","name":"Ignored"}]}"""
        val rows = tree().search("hobbit")
        assertEquals(listOf("The Hobbit", "Hobbit Tales"), titles(rows))
        assertEquals(listOf(NodeKind.BOOK, NodeKind.BOOK), rows.map { it.kind })
        assertTrue(requests.any { it.startsWith("/api/libraries/lib-1/search?") && it.contains("q=hobbit") })
        // Only the book library is searched.
        assertFalse(requests.any { it.contains("lib-2") })
    }

    @Test
    fun aVoiceQueryTakesTheFirstTitleContainingIt() = runBlocking {
        routes["/api/libraries/lib-1/search"] = """{"book":[
            {"libraryItem":${item("li-1", "Messiah of Arrakis")}},{"libraryItem":${item("li-2", "Dune")}}],"series":[]}"""
        // The second result is the one whose title contains the words.
        assertEquals("li-2", tree().bestMatch("dune")!!.id)
        // No title contains them: the first result is taken.
        assertEquals("li-1", tree().bestMatch("a worm")!!.id)
    }

    @Test
    fun aFailedOrEmptySearchIsEmpty() = runBlocking {
        assertTrue(tree().search("   ").isEmpty())
        server.shutdown()
        assertTrue(tree().search("anything").isEmpty())
        assertNull(tree().bestMatch("anything"))
    }

    @Test
    fun ofSeveralBooksInProgressTheLatestIsPlayed() = runBlocking {
        routes["/api/me/items-in-progress"] = """{"libraryItems":[
            ${item("li-1", "Older").dropLast(1)},"progressLastUpdate":10},
            ${item("li-2", "Newer").dropLast(1)},"progressLastUpdate":99}
        ]}"""
        assertEquals("li-2", tree().bestMatch("")!!.id)
    }

    @Test
    fun aBlankVoiceQueryTakesTheMostRecentBookInProgress() = runBlocking {
        routes["/api/me/items-in-progress"] = """{"libraryItems":[${item("li-1", "Now").dropLast(1)},"progressLastUpdate":5}]}"""
        assertEquals("li-1", tree().bestMatch("")!!.id)
    }

    // ---- items and the small pure parts

    @Test
    fun onGetItemKnowsTheTabsAndFetchesABook() = runBlocking {
        val t = tree()
        assertEquals("Library", t.item(BrowseIds.LIBRARY)!!.title)
        routes["/api/items/li-1"] = item("li-1", "Fetched")
        val book = t.item("li-1")!!
        assertEquals("Fetched", book.title)
        assertEquals(NodeKind.BOOK, book.kind)
        assertNull(t.item("nonsense:id"))
        assertEquals("Last", t.children(BrowseIds.RECENT_ROOT).single().title)
    }

    @Test
    fun bookIdsAreTheBareLibraryItemId() {
        assertEquals("li-1", BrowseIds.bookId("li-1"))
        assertEquals("li-1", BrowseIds.bookId("book:li-1"))
        assertNull(BrowseIds.bookId("li-1#3"))
        assertNull(BrowseIds.bookId("tab:continue"))
        assertNull(BrowseIds.bookId(""))
    }

    @Test
    fun nodesSurviveTheJsonRoundTrip() {
        val n = Node("li-1", "T", "A", "http://x/cover", NodeKind.BOOK, 0.5, 60.0)
        assertEquals(n, Node.fromJson(n.toJson()))
        val bare = Node("f", "Folder")
        assertEquals(bare, Node.fromJson(bare.toJson()))
    }

    @Test
    fun noSignalTheRootStaysTheTwoTabs() = runBlocking {
        online = false
        assertEquals(listOf("Downloads", "Library"), titles(tree().children(BrowseIds.ROOT)))
        assertTrue(requests.isEmpty())
    }

    @Test
    fun onlineTheRootStaysTheTwoTabsEvenWithDownloads() = runBlocking {
        downloads = object : DownloadedBooksSource {
            override fun books() = listOf(BrowseBook("li-5", "Offline", "Writer", null, 0.5, 100.0))
        }
        assertEquals(listOf("Downloads", "Library"), titles(tree().children(BrowseIds.ROOT)))
    }

    // ---- ADR-0084: what is on the phone waits for no network

    private fun held() = object : DownloadedBooksSource {
        override fun books() = listOf(BrowseBook("li-1", "Held", "Someone"))
    }

    @Test
    fun downloadsAreTheHeldBooksWithNoRequestEvenWithNoAccount() = runBlocking {
        account = null
        downloads = held()
        assertEquals(listOf("Held"), titles(tree().children(BrowseIds.DOWNLOADS)))
        assertTrue(requests.isEmpty())
    }

    @Test
    fun downloadsAndTheRootDoNotWaitForATippaniServerThatDoesNotAnswer() = runBlocking {
        // The check of the Tippani server (is Audiobookshelf reachable through it) used to come first, and took as long as its limits.
        val silent = MockWebServer()
        silent.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) = MockResponse().setSocketPolicy(SocketPolicy.NO_RESPONSE)
        }
        silent.start()
        try {
            val gw = TippaniGateway({ ServerLink(silent.url("/").toString().trimEnd('/'), "dev-token") })
            downloads = held()
            val t = BrowseTree(
                net = AbsNet(vault, gateway = gw), account = { account }, labels = EnglishLabels, cache = cache,
                downloads = { downloads }, lastBook = { null }, online = { online }, now = { clock },
            )
            val started = System.nanoTime()
            assertEquals(listOf("Held"), titles(t.children(BrowseIds.DOWNLOADS)))
            assertEquals(2, t.children(BrowseIds.ROOT).size)
            assertTrue("answered from the phone, not after the server's limits", (System.nanoTime() - started) / 1_000_000 < 1_500)
        } finally {
            runCatching { silent.shutdown() }
        }
    }

    @Test
    fun withNoSignalAFolderMakesNoRequestAndSaysWhy() = runBlocking {
        online = false
        val nodes = tree().children(BrowseIds.LIBRARY)
        assertEquals(1, nodes.size)
        assertEquals(BrowseIds.NO_SIGNAL, nodes[0].id)
        assertTrue(requests.isEmpty())
    }

    @Test
    fun withNoSignalPlayMyAudiobookTakesTheLastCopy() = runBlocking {
        val key = "acct|${server.url("/").toString().trimEnd('/')}|continue"
        cache.put(key, listOf(Node("li-5", "Kept", kind = NodeKind.BOOK)))
        clock += 3_600_000 // long past the time a copy is fresh
        online = false
        assertEquals("li-5", tree().bestMatch("")!!.id)
        assertTrue(requests.isEmpty())
    }

    @Test
    fun quickSaysNoSignalForTheLibraryAndNothingElse() = runBlocking {
        assertNull(tree().quick(BrowseIds.LIBRARY))
        online = false
        assertEquals(listOf("No signal"), titles(tree().quick(BrowseIds.LIBRARY)!!))
        assertEquals(listOf("No signal"), titles(tree().quick(BrowseIds.libraryPartId(2))!!))
        assertNull(tree().quick(BrowseIds.ROOT))
        assertTrue(requests.isEmpty())
    }

    @Test
    fun whatNeedsNoNetworkIsTheResumeRowTheTabsAndTheDownloads() {
        val t = tree()
        assertTrue(t.needsNoNetwork(BrowseIds.DOWNLOADS))
        assertTrue(t.needsNoNetwork(BrowseIds.RECENT_ROOT))
        assertTrue(t.needsNoNetwork(BrowseIds.ROOT))
        assertFalse(t.needsNoNetwork(BrowseIds.LIBRARY))
        assertFalse(t.needsNoNetwork(BrowseIds.libraryPartId(1)))
    }
}
