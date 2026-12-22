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
    override val tabContinue = "Continue"
    override val tabRecent = "Recent"
    override val tabLibraries = "Libraries"
    override val tabDownloads = "Downloads"
    override val authors = "Authors"
    override val series = "Series"
    override val collections = "Collections"
    override val discovery = "Discovery"
    override val signIn = "Sign in on your phone"
    override val unreachable = "Can't reach Audiobookshelf"
    override val unreachableHint = "Check the phone's connection"
    override val noSignal = "No signal"
    override val tippaniUnreachable = "Can't reach your Tippani server"
    override val absUnreachable = "Your Tippani server can't reach Audiobookshelf"
    override val offlineHint = "Showing what is on this phone"
    override val nothingDownloaded = "Nothing downloaded"
    override fun books(count: Int) = if (count == 1) "1 book" else "$count books"
    override fun items(count: Int) = if (count == 1) "1 item" else "$count items"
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
    private var settings = BrowseSettings()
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
        settings = { settings },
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
    fun rootIsFourTabsInOrder() = runBlocking {
        val root = tree().children(BrowseIds.ROOT)
        assertEquals(listOf("Continue", "Recent", "Libraries", "Downloads"), titles(root))
        assertEquals(listOf("tab:continue", "tab:recent", "tab:libraries", "tab:downloads"), root.map { it.id })
        assertTrue(root.all { it.kind == NodeKind.FOLDER })
        // The root needs no network.
        assertTrue(requests.isEmpty())
    }

    @Test
    fun noAccountShowsOnlyTheSignInRow() = runBlocking {
        account = null
        val root = tree().children(BrowseIds.ROOT)
        assertEquals(1, root.size)
        assertEquals("Sign in on your phone", root[0].title)
        assertEquals(NodeKind.INFO, root[0].kind)
        assertTrue(tree().children(BrowseIds.CONTINUE).isEmpty())
        assertTrue(requests.isEmpty())
    }

    @Test
    fun accountWithEmptyVaultShowsTheSignInRow() = runBlocking {
        vault.json = null
        assertEquals(listOf("Sign in on your phone"), titles(tree().children(BrowseIds.ROOT)))
    }

    @Test
    fun aRefusedRefreshShowsTheSignInRow() = runBlocking {
        validToken = "other"
        // The stored access token is refused and there is no refresh token to try.
        vault.json = JSONObject(connection("tok")).also { it.getJSONObject("tokens").put("refresh", "") }.toString()
        assertEquals(listOf("Sign in on your phone"), titles(tree().children(BrowseIds.CONTINUE)))
    }

    @Test
    fun librariesListsBookLibrariesOnly() = runBlocking {
        val libs = tree().children(BrowseIds.LIBRARIES)
        assertEquals(listOf("My Books"), titles(libs))
        assertEquals("lib:lib-1", libs[0].id)
        val folders = tree().children("lib:lib-1")
        assertEquals(listOf("Authors", "Series", "Collections", "Discovery"), titles(folders))
        assertTrue(folders.all { it.kind == NodeKind.FOLDER })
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

    @Test
    fun continueIsMostRecentFirstWithPlayedShare() = runBlocking {
        routes["/api/me/items-in-progress"] = """{"libraryItems":[
            ${item("li-1", "Older").dropLast(1)},"progressLastUpdate":10},
            ${item("li-2", "Newer").dropLast(1)},"progressLastUpdate":99}
        ]}"""
        val rows = tree().children(BrowseIds.CONTINUE)
        assertEquals(listOf("Newer", "Older"), titles(rows))
        assertEquals("li-2", rows[0].id)
        assertEquals(NodeKind.BOOK, rows[0].kind)
        assertEquals("An Author", rows[0].subtitle)
        assertEquals(1.0, rows[0].progress!!, 0.0)
        assertEquals(0.25, rows[1].progress!!, 0.0)
        assertTrue(rows[0].artworkUrl!!.endsWith("/api/items/li-2/cover?width=400&format=webp"))
        assertFalse(rows[0].artworkUrl!!.contains("tok"))
    }

    @Test
    fun recentComesFromTheRecentlyAddedShelf() = runBlocking {
        routes["/api/libraries/lib-1/personalized"] = """[
            {"id":"continue-listening","entities":[${item("li-7", "Not this")}]},
            {"id":"recently-added","entities":[${item("li-3", "Three")},${item("li-4", "Four")}]},
            {"id":"discover","entities":[${item("li-8", "Found")}]}]"""
        assertEquals(listOf("Four", "Three"), titles(tree().children(BrowseIds.RECENT)))
        assertEquals(listOf("Found"), titles(tree().children("list:lib-1:discovery")))
    }

    @Test
    fun authorsBelowTheLimitAreListedAbove100AreGroupedByLetter() = runBlocking {
        fun authors(n1: Int, n2: Int): String {
            val rows = (1..n1).map { """{"id":"a$it","name":"Author $it","numBooks":2}""" } +
                (1..n2).map { """{"id":"b$it","name":"Boris $it","numBooks":1}""" }
            return """{"authors":[${rows.joinToString(",")}]}"""
        }
        routes["/api/libraries/lib-1/authors"] = authors(60, 40)
        val flat = tree().children("list:lib-1:authors")
        assertEquals(100, flat.size)
        assertTrue(flat.all { it.id.startsWith("author:lib-1:") })
        assertEquals("2 books", flat.first { it.id.endsWith("a1") }.subtitle)

        // 101 exceeds the default limit of 100.
        routes["/api/libraries/lib-1/authors"] = authors(60, 41)
        clock += 60_000
        val grouped = tree().children("list:lib-1:authors")
        assertEquals(listOf("A", "B"), titles(grouped))
        assertEquals(listOf("60 items", "41 items"), grouped.map { it.subtitle })
        assertEquals("list:lib-1:authors:letter:B", grouped[1].id)
        val b = tree().children("list:lib-1:authors:letter:B")
        assertEquals(41, b.size)
        assertTrue(b.all { it.title.startsWith("Boris") })
    }

    @Test
    fun theDrawdownLimitIsASetting() = runBlocking {
        settings = BrowseSettings(drawdownLimit = 2)
        routes["/api/libraries/lib-1/authors"] =
            """{"authors":[{"id":"1","name":"Ann"},{"id":"2","name":"Bob"},{"id":"3","name":"Béla"}]}"""
        val grouped = tree().children("list:lib-1:authors")
        // Béla files under B, not under a separate letter.
        assertEquals(listOf("A", "B"), titles(grouped))
    }

    @Test
    fun seriesBooksAreInSequenceOrderTitledWithTheNumber() = runBlocking {
        routes["/api/libraries/lib-1/items"] = """{"total":4,"results":[
            ${item("li-1", "Two", extra = ",\"seriesName\":\"Saga #2\"")},
            ${item("li-2", "One").dropLast(1).replace("\"media\"", "\"seriesSequence\":\"1\",\"media\"")}},
            ${item("li-3", "OneAndAHalf").dropLast(1).replace("\"media\"", "\"seriesSequence\":1.5,\"media\"")}},
            ${item("li-4", "Loose")}]}"""
        val up = tree().children("series:lib-1:ser_1")
        assertEquals(listOf("1. One", "1.5. OneAndAHalf", "2. Two", "Loose"), titles(up))
        // The id stays the library item id, whatever the title says.
        assertEquals(listOf("li-2", "li-3", "li-1", "li-4"), up.map { it.id })
        assertTrue(requests.any { it.contains("filter=series.c2VyXzE%3D") })

        settings = BrowseSettings(seriesAscending = false)
        val down = tree().children("series:lib-1:ser_1")
        assertEquals(listOf("2. Two", "1.5. OneAndAHalf", "1. One", "Loose"), titles(down))
    }

    @Test
    fun authorBooksAskForTheAuthorFilter() = runBlocking {
        routes["/api/libraries/lib-1/items"] = """{"total":2,"results":[${item("li-1", "Zed")},${item("li-2", "Abe")}]}"""
        assertEquals(listOf("Abe", "Zed"), titles(tree().children("author:lib-1:aut_1")))
        assertTrue(requests.any { it.contains("filter=authors.YXV0XzE%3D") })
    }

    @Test
    fun seriesAndCollectionsListWithBookCounts() = runBlocking {
        routes["/api/libraries/lib-1/series"] =
            """{"total":1,"results":[{"id":"ser_1","name":"Saga","books":[{"id":"li-1"},{"id":"li-2"}]}]}"""
        routes["/api/libraries/lib-1/collections"] =
            """{"total":1,"results":[{"id":"col_1","name":"Favourites","books":[{"id":"li-3"}]}]}"""
        routes["/api/collections/col_1"] = """{"books":[${item("li-3", "Kept")}]}"""
        val series = tree().children("list:lib-1:series")
        assertEquals("Saga", series[0].title)
        assertEquals("2 books", series[0].subtitle)
        assertEquals("series:lib-1:ser_1", series[0].id)
        val coll = tree().children("list:lib-1:collections")
        assertEquals("1 book", coll[0].subtitle)
        assertEquals(listOf("Kept"), titles(tree().children(coll[0].id)))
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
        routes["/api/libraries/lib-1/authors"] = """{"authors":[{"id":"1","name":"Ann"}]}"""
        val t = tree()
        t.children("list:lib-1:authors")
        t.children("list:lib-1:authors")
        t.children("list:lib-1:authors")
        assertEquals(1, requests.count { it.startsWith("/api/libraries/lib-1/authors") })
    }

    // ---- offline and failure

    @Test
    fun anOfflinePhoneAnswersFromTheLastGoodListing() = runBlocking {
        routes["/api/libraries/lib-1/authors"] = """{"authors":[{"id":"1","name":"Ann","numBooks":3}]}"""
        assertEquals(listOf("Ann"), titles(tree().children("list:lib-1:authors")))
        // Server gone; the memory copy is old.
        server.shutdown()
        clock += 3_600_000
        assertEquals(listOf("Ann"), titles(tree().children("list:lib-1:authors")))
        // A new process: memory empty, the disk copy answers.
        cache.dropMemory()
        val again = tree().children("list:lib-1:authors")
        assertEquals(listOf("Ann"), titles(again))
        assertEquals("3 books", again[0].subtitle)
    }

    @Test
    fun aServerErrorAlsoFallsBackToTheCopy() = runBlocking {
        routes["/api/libraries/lib-1/authors"] = """{"authors":[{"id":"1","name":"Ann"}]}"""
        tree().children("list:lib-1:authors")
        routes.remove("/api/libraries/lib-1/authors")
        clock += 60_000
        assertEquals(listOf("Ann"), titles(tree().children("list:lib-1:authors")))
    }

    @Test
    fun withNoCopyAFailureIsOneInfoRowNotAnError() = runBlocking {
        server.shutdown()
        val rows = tree().children("list:lib-1:authors")
        assertEquals(1, rows.size)
        assertEquals(NodeKind.INFO, rows[0].kind)
        assertEquals("Can't reach Audiobookshelf", rows[0].title)
        assertEquals("Check the phone's connection", rows[0].subtitle)
        // The static parts of the tree still answer.
        assertEquals(4, tree().children(BrowseIds.ROOT).size)
        assertEquals(4, tree().children("lib:lib-1").size)
    }

    @Test
    fun anotherAccountDoesNotSeeTheCopy() = runBlocking {
        routes["/api/libraries/lib-1/authors"] = """{"authors":[{"id":"1","name":"Ann"}]}"""
        tree().children("list:lib-1:authors")
        server.shutdown()
        clock += 3_600_000
        account = "someone-else"
        assertEquals("Can't reach Audiobookshelf", tree().children("list:lib-1:authors")[0].title)
    }

    @Test
    fun a401RefreshesOnceAndTheListingStillArrives() = runBlocking {
        validToken = "fresh-later"
        routes["/api/libraries/lib-1/authors"] = """{"authors":[{"id":"1","name":"Ann"}]}"""
        val rows = tree().children("list:lib-1:authors")
        assertEquals(listOf("Ann"), titles(rows))
        assertEquals(1, refreshes)
        assertEquals("ref2", JSONObject(vault.json!!).getJSONObject("tokens").getString("refresh"))
    }

    // ---- search

    @Test
    fun searchAnswersTitlesThenSeries() = runBlocking {
        routes["/api/libraries/lib-1/search"] = """{
            "book":[{"libraryItem":${item("li-1", "The Hobbit")},"matchKey":"title"},{"libraryItem":${item("li-2", "Hobbit Tales")}}],
            "series":[{"series":{"id":"ser_1","name":"Hobbit Saga"},"books":[${item("li-1", "The Hobbit")}]}],
            "authors":[{"id":"x","name":"Ignored"}]}"""
        val rows = tree().search("hobbit")
        assertEquals(listOf("The Hobbit", "Hobbit Tales", "Hobbit Saga"), titles(rows))
        assertEquals(listOf(NodeKind.BOOK, NodeKind.BOOK, NodeKind.FOLDER), rows.map { it.kind })
        assertEquals("series:lib-1:ser_1", rows[2].id)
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
    fun aBlankVoiceQueryTakesTheMostRecentBookInProgress() = runBlocking {
        routes["/api/me/items-in-progress"] = """{"libraryItems":[${item("li-1", "Now").dropLast(1)},"progressLastUpdate":5}]}"""
        assertEquals("li-1", tree().bestMatch("")!!.id)
    }

    // ---- items and the small pure parts

    @Test
    fun onGetItemKnowsTheTabsAndFetchesABook() = runBlocking {
        val t = tree()
        assertEquals("Recent", t.item(BrowseIds.RECENT)!!.title)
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
    fun base64MatchesTheStandardAlphabet() {
        assertEquals("TWFu", BrowseTree.base64("Man"))
        assertEquals("TWE=", BrowseTree.base64("Ma"))
        assertEquals("TQ==", BrowseTree.base64("M"))
        assertEquals("c2VyXzE=", BrowseTree.base64("ser_1"))
    }

    @Test
    fun lettersAndSequenceText() {
        assertEquals("A", BrowseTree.letterOf("  abe"))
        assertEquals("E", BrowseTree.letterOf("Élan"))
        assertEquals("#", BrowseTree.letterOf("1984"))
        assertEquals("#", BrowseTree.letterOf(""))
        assertEquals("3", BrowseTree.sequenceText(3.0))
        assertEquals("3.5", BrowseTree.sequenceText(3.5))
    }

    @Test
    fun nodesSurviveTheJsonRoundTrip() {
        val n = Node("li-1", "T", "A", "http://x/cover", NodeKind.BOOK, 0.5, 60.0)
        assertEquals(n, Node.fromJson(n.toJson()))
        val bare = Node("f", "Folder")
        assertEquals(bare, Node.fromJson(bare.toJson()))
    }

    @Test
    fun noSignalTheRootIsTheDownloadsLedByWhy() = runBlocking {
        online = false
        downloads = object : DownloadedBooksSource {
            override fun books() = listOf(BrowseBook("li-5", "Offline", "Writer", null, 0.5, 100.0))
        }
        val root = tree().children(BrowseIds.ROOT)
        assertEquals(listOf("No signal", "Offline"), titles(root))
        assertEquals(NodeKind.INFO, root.first().kind)
        assertTrue(requests.isEmpty())
    }

    @Test
    fun noSignalAndNothingDownloadedSaysSo() = runBlocking {
        online = false
        assertEquals(
            listOf("No signal", "Nothing downloaded"),
            titles(tree().children(BrowseIds.ROOT)),
        )
    }

    @Test
    fun onlineTheRootStaysTheFourTabsEvenWithDownloads() = runBlocking {
        downloads = object : DownloadedBooksSource {
            override fun books() = listOf(BrowseBook("li-5", "Offline", "Writer", null, 0.5, 100.0))
        }
        assertEquals(
            listOf("Continue", "Recent", "Libraries", "Downloads"),
            titles(tree().children(BrowseIds.ROOT)),
        )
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
    fun downloadsAndALibrarysFoldersDoNotWaitForATippaniServerThatDoesNotAnswer() = runBlocking {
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
                settings = { settings }, downloads = { downloads }, lastBook = { null }, online = { online }, now = { clock },
            )
            val started = System.nanoTime()
            assertEquals(listOf("Held"), titles(t.children(BrowseIds.DOWNLOADS)))
            assertEquals(4, t.children("lib:lib-1").size)
            assertTrue("answered from the phone, not after the server's limits", (System.nanoTime() - started) / 1_000_000 < 1_500)
        } finally {
            runCatching { silent.shutdown() }
        }
    }

    @Test
    fun withNoSignalAFolderMakesNoRequestAndSaysWhy() = runBlocking {
        online = false
        val nodes = tree().children(BrowseIds.CONTINUE)
        assertEquals(1, nodes.size)
        assertEquals(BrowseIds.NO_SIGNAL, nodes[0].id)
        assertTrue(requests.isEmpty())
    }

    @Test
    fun withNoSignalAFolderAnswersFromItsLastCopy() = runBlocking {
        val key = "acct|${server.url("/").toString().trimEnd('/')}|continue"
        cache.put(key, listOf(Node("li-5", "Kept", kind = NodeKind.BOOK)))
        clock += 3_600_000 // long past the time a copy is fresh
        online = false
        assertEquals(listOf("Kept"), titles(tree().children(BrowseIds.CONTINUE)))
        assertTrue(requests.isEmpty())
    }

    @Test
    fun quickRootIsTheFourTabsWithNoRequest() = runBlocking {
        assertEquals(listOf("Continue", "Recent", "Libraries", "Downloads"), titles(tree().quick(BrowseIds.ROOT)!!))
        assertTrue(requests.isEmpty())
    }

    @Test
    fun quickRootIsTheDownloadsLedByWhyWhenThereIsNoSignal() = runBlocking {
        online = false
        downloads = held()
        assertEquals(listOf("No signal", "Held"), titles(tree().quick(BrowseIds.ROOT)!!))
    }

    @Test
    fun quickRootIsTheSignInRowWithNoAccount() = runBlocking {
        account = null
        assertEquals(listOf("Sign in on your phone"), titles(tree().quick(BrowseIds.ROOT)!!))
    }

    @Test
    fun quickATabIsItsHeldCopyOrNothing() = runBlocking {
        assertEquals(null, tree().quick(BrowseIds.CONTINUE))
        cache.put("acct|${server.url("/").toString().trimEnd('/')}|continue", listOf(Node("li-5", "Kept", kind = NodeKind.BOOK)))
        assertEquals(listOf("Kept"), titles(tree().quick(BrowseIds.CONTINUE)!!))
        assertTrue(requests.isEmpty())
    }

    @Test
    fun whatNeedsNoNetworkIsTheResumeRowTheDownloadsAndALibrarysFolders() {
        val t = tree()
        assertTrue(t.needsNoNetwork(BrowseIds.DOWNLOADS))
        assertTrue(t.needsNoNetwork(BrowseIds.RECENT_ROOT))
        assertTrue(t.needsNoNetwork("lib:lib-1"))
        assertFalse(t.needsNoNetwork(BrowseIds.CONTINUE))
        assertFalse(t.needsNoNetwork(BrowseIds.ROOT))
        assertFalse(t.needsNoNetwork("list:lib-1:authors"))
    }
}
