package io.github.aaronified.tippani.listen

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/// The time budget for a folder in Android Auto (ADR-0084). Real time, with short limits, so nothing here is fake: a budget of 150 ms
/// stands for the 2.5 seconds of the service.
class BrowseBudgetTest {
    private val background = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @After
    fun stop() = background.cancel()

    private fun book(id: String) = Node(id, "Book $id", kind = NodeKind.BOOK)
    private val loadingRow = Node(BrowseIds.LOADING, "Loading", kind = NodeKind.INFO)

    private class Told {
        val calls = Collections.synchronizedList(ArrayList<Pair<String, List<Node>>>())
        val first = CountDownLatch(1)
        fun record(parent: String, nodes: List<Node>) {
            calls.add(parent to nodes)
            first.countDown()
        }
    }

    private fun budget(
        told: Told,
        budgetMs: Long = 150,
        local: (String) -> Boolean = { it == BrowseIds.DOWNLOADS },
        quick: suspend (String) -> List<Node>? = { null },
        full: suspend (String) -> List<Node>,
    ) = BrowseBudget(
        scope = background,
        full = full,
        quick = quick,
        local = local,
        placeholder = { listOf(loadingRow) },
        changed = told::record,
        budgetMs = budgetMs,
    )

    @Test
    fun aFastAnswerWinsAndNobodyIsToldAboutIt() = runBlocking {
        val told = Told()
        val b = budget(told) { delay(10); listOf(book("a")) }
        assertEquals(listOf(book("a")), b.children(BrowseIds.CONTINUE))
        delay(100)
        assertTrue("an answer given in time is not announced again", told.calls.isEmpty())
    }

    @Test
    fun aSlowAnswerGivesTheLoadingRowAtTheBudgetThenTellsTheCarWhenItArrives() = runBlocking {
        val told = Told()
        val started = System.nanoTime()
        val b = budget(told) { delay(600); listOf(book("a"), book("b")) }
        val got = b.children(BrowseIds.CONTINUE)
        val tookMs = (System.nanoTime() - started) / 1_000_000
        assertEquals(listOf(loadingRow), got)
        assertTrue("answered at the budget, not when the server did ($tookMs ms)", tookMs in 100..450)
        // The call to the server was not cancelled: it finishes, and the car is told.
        assertTrue(told.first.await(3, TimeUnit.SECONDS))
        assertEquals(listOf(BrowseIds.CONTINUE to listOf(book("a"), book("b"))), told.calls.toList())
    }

    @Test
    fun theKnownAnswerComesAtOnceWhileTheServerIsAsked() = runBlocking {
        val told = Told()
        val b = budget(told, quick = { listOf(book("old")) }) { delay(400); listOf(book("old"), book("new")) }
        val started = System.nanoTime()
        assertEquals(listOf(book("old")), b.children(BrowseIds.CONTINUE))
        assertTrue("no waiting for the server", (System.nanoTime() - started) / 1_000_000 < 100)
        assertTrue(told.first.await(3, TimeUnit.SECONDS))
        assertEquals(listOf(book("old"), book("new")), told.calls.single().second)
    }

    @Test
    fun anAnswerThatIsTheSameAsWhatTheCarHasIsNotAnnounced() = runBlocking {
        val told = Told()
        val b = budget(told, quick = { listOf(book("a")) }) { delay(50); listOf(book("a")) }
        assertEquals(listOf(book("a")), b.children(BrowseIds.CONTINUE))
        delay(300)
        assertTrue(told.calls.isEmpty())
    }

    @Test
    fun theSecondOpenIsInstantAndIsRefreshedBehind() = runBlocking {
        val told = Told()
        val calls = AtomicInteger()
        val b = budget(told) {
            val n = calls.incrementAndGet()
            if (n == 1) listOf(book("a")) else { delay(300); listOf(book("a"), book("b")) }
        }
        assertEquals(listOf(book("a")), b.children(BrowseIds.CONTINUE))
        val started = System.nanoTime()
        assertEquals("the copy from the first open", listOf(book("a")), b.children(BrowseIds.CONTINUE))
        assertTrue((System.nanoTime() - started) / 1_000_000 < 100)
        assertTrue(told.first.await(3, TimeUnit.SECONDS))
        assertEquals(listOf(book("a"), book("b")), told.calls.single().second)
    }

    @Test
    fun aFolderThatNeedsNoNetworkIsAnsweredDirectlyWithNoBudgetAndNoTelling() = runBlocking {
        val told = Told()
        val b = budget(told, budgetMs = 10) { delay(60); listOf(book("held")) }
        // Slower than the budget, and still the real answer: the phone's own list is never replaced by a placeholder.
        assertEquals(listOf(book("held")), b.children(BrowseIds.DOWNLOADS))
        assertTrue(told.calls.isEmpty())
    }

    @Test
    fun anAnswerThatIsOnlyAReasonIsNotKeptForTheNextOpen() = runBlocking {
        val told = Told()
        val reason = Node(BrowseIds.UNREACHABLE, "Can't reach", kind = NodeKind.INFO)
        val calls = AtomicInteger()
        val b = budget(told) { if (calls.incrementAndGet() == 1) listOf(reason) else listOf(book("a")) }
        assertEquals(listOf(reason), b.children(BrowseIds.CONTINUE))
        delay(50)
        // Asked again, not answered with the old reason.
        assertEquals(listOf(book("a")), b.children(BrowseIds.CONTINUE))
        assertEquals(2, calls.get())
    }

    @Test
    fun callersAtTheSameTimeShareOneCallToTheServer() = runBlocking {
        val told = Told()
        val calls = AtomicInteger()
        val b = budget(told, budgetMs = 1_000) { calls.incrementAndGet(); delay(200); listOf(book("a")) }
        // A car pages a long list: several asks for the same folder arrive together.
        val all = (1..4).map { async(Dispatchers.IO) { b.children(BrowseIds.CONTINUE) } }.awaitAll()
        assertTrue(all.all { it == listOf(book("a")) })
        assertEquals(1, calls.get())
    }

    @Test
    fun aServerThatFailsEndsInTheBackgroundAndTheCarKeepsWhatItWasGiven() = runBlocking {
        val told = Told()
        val b = budget(told, quick = { listOf(book("old")) }) { delay(20); throw IllegalStateException("boom") }
        assertEquals(listOf(book("old")), b.children(BrowseIds.CONTINUE))
        delay(200)
        assertTrue(told.calls.isEmpty())
        assertFalse("the next open is still answered", b.children(BrowseIds.CONTINUE).isEmpty())
    }

    @Test
    fun anAnswerThatLandsRightAfterTheBudgetIsStillAnnounced() = runBlocking {
        val told = Told()
        // The server answers a few milliseconds after the budget ends.
        val b = budget(told, budgetMs = 100) { delay(115); listOf(book("late")) }
        assertEquals(listOf(loadingRow), b.children(BrowseIds.CONTINUE))
        assertTrue(told.first.await(3, TimeUnit.SECONDS))
        assertEquals(listOf(book("late")), told.calls.first().second)
    }
}
