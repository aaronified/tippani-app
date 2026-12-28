package io.github.aaronified.tippani.listen

import okhttp3.OkHttpClient
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.SocketPolicy
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/// The posters of the rows in a car: the address a row carries, and what its provider may fetch for it.
class PosterLookupTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private lateinit var server: MockWebServer
    private lateinit var dir: File
    private val listed = ListedBooks()
    private val kept = HashMap<String, File>()
    private var playing: String? = null
    private val refreshed = ArrayList<String>()
    private var callMs = 5_000L

    @Before
    fun start() {
        server = MockWebServer()
        server.start()
        dir = File(tmp.root, "artwork")
    }

    @After
    fun stop() {
        runCatching { server.shutdown() }
    }

    private fun lookup() = PosterLookup(
        dir = dir,
        kept = { kept[it] },
        playing = { playing },
        keepPlaying = { id -> refreshed.add(id); kept[id] = tmp.newFile("continue-$id").apply { writeText("playing") } },
        listed = listed::has,
        transport = {
            OkHttpTransport(PosterLookup.bounded(OkHttpClient(), callMs)) { server.url("/").toString().trimEnd('/') }
        },
        shrink = { source, out -> source.copyTo(out, overwrite = true); true },
    )

    @Test
    fun aBooksRowCarriesTheAddressThisAppServesAndThatListsIt() {
        assertEquals("content://app.artwork/cover/li-1", listed.address("app.artwork", "li-1"))
        assertTrue(listed.has("li-1"))
        assertNull(listed.address("app.artwork", "../li-2"))
        assertTrue(!listed.has("../li-2") && !listed.has("li-2"))
    }

    @Test
    fun anIdTheTreeNeverListedIsNotFetched() {
        server.enqueue(MockResponse().setBody("picture"))
        assertNull(lookup().small("li-1"))
        assertEquals(0, server.requestCount)
    }

    @Test
    fun anIdThatCouldClimbOutOfTheFolderIsRefused() {
        // Even where a file answers to it.
        kept["../x"] = tmp.newFile("elsewhere").apply { writeText("not a cover") }
        assertNull(lookup().small("../x"))
        assertEquals(0, server.requestCount)
    }

    @Test
    fun aListedBooksCoverIsFetchedOnceIntoTheCacheAndNowhereElse() {
        listed.address("app.artwork", "li-1")
        playing = "li-9"
        server.enqueue(MockResponse().setBody("picture"))
        val file = lookup().small("li-1")!!
        assertEquals(File(dir, "li-1.jpg"), file)
        assertEquals("picture", file.readText())
        assertEquals("/api/items/li-1/cover?width=400&format=webp", server.takeRequest().path)
        // The poster kept for continuing is left alone, and the second ask makes no request.
        assertTrue(refreshed.isEmpty())
        assertEquals(file, lookup().small("li-1"))
        assertEquals(1, server.requestCount)
        assertEquals(listOf("li-1.jpg"), dir.list()!!.toList())
    }

    @Test
    fun aPosterThePhoneKeepsIsUsedWithNoRequest() {
        listed.address("app.artwork", "li-1")
        kept["li-1"] = tmp.newFile("download").apply { writeText("downloaded") }
        assertEquals("downloaded", lookup().small("li-1")!!.readText())
        assertEquals(0, server.requestCount)
    }

    @Test
    fun theBookBeingContinuedIsKeptTheWayItWas() {
        playing = "li-1"
        assertEquals("playing", lookup().small("li-1")!!.readText())
        assertEquals(listOf("li-1"), refreshed)
        assertEquals(0, server.requestCount)
    }

    @Test
    fun aFailedFetchGivesNothingAndLeavesNothing() {
        listed.address("app.artwork", "li-1")
        server.enqueue(MockResponse().setResponseCode(404))
        assertNull(lookup().small("li-1"))
        assertEquals(emptyList<String>(), dir.list()!!.toList())
    }

    @Test
    fun aServerThatNeverAnswersIsGivenUpOn() {
        listed.address("app.artwork", "li-1")
        callMs = 500
        server.enqueue(MockResponse().setSocketPolicy(SocketPolicy.NO_RESPONSE))
        val started = System.nanoTime()
        assertNull(lookup().small("li-1"))
        assertTrue((System.nanoTime() - started) / 1_000_000 < 3_000)
    }
}
