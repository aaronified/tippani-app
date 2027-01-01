package io.github.aaronified.tippani.listen

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/// How long Android Auto waits for a folder (ADR-0084). The owner, 10 December 2026: "the phone searches for network quite
/// some time before opening downloads. It should open downloads within 2-3 seconds in android auto if assets are not loaded
/// by then, and then keep loading."
///
/// A folder that needs the network gets [budgetMs] to answer. If the server has not answered by then, the car is given what is
/// known (the last answer for that folder, or one "Connecting" row) and the call to the server is NOT cancelled: when it
/// finishes, [changed] is told, and the service calls `notifyChildrenChanged` so the car asks again.
///
/// A folder that was answered before is answered from that copy at once, and refreshed behind it, so the second open is
/// instant: stale-while-revalidate. The copy is never given where [quick] can already say what is wrong (no signal), it is
/// forgotten when a call fails, and [restart] drops it when the network changes (ADR-0161). A folder that needs no network
/// ([local]: the two tabs, Downloads, the resume row) is answered directly and never waits on anything else.
///
/// No Android types, so a JVM test runs it. [scope] outlives any one request: a caller going away must not end the call to the
/// server, which is what makes "then keep loading" true.
@OptIn(ExperimentalCoroutinesApi::class)
class BrowseBudget(
    private val scope: CoroutineScope,
    private val full: suspend (String) -> List<Node>,
    private val quick: suspend (String) -> List<Node>?,
    private val local: (String) -> Boolean,
    private val placeholder: () -> List<Node>,
    private val changed: (String, List<Node>) -> Unit,
    private val budgetMs: Long = DEFAULT_BUDGET_MS,
    private val now: () -> Long = System::currentTimeMillis,
) {
    /// One call to the server for one folder. [placeholderGiven] is set when a caller was answered with the placeholder: that
    /// caller must be told when the real answer arrives.
    private class Flight(val answer: Deferred<List<Node>>) {
        val placeholderGiven = AtomicBoolean(false)
    }

    /// Why a folder could not be filled, as the car has just been told it, and when.
    private class Told(val nodes: List<Node>, val at: Long)

    private val last = ConcurrentHashMap<String, List<Node>>()
    private val told = ConcurrentHashMap<String, Told>()

    /// Raised by [restart]: an answer from before it is neither kept nor announced.
    @Volatile
    private var network = 0
    private val flights = ConcurrentHashMap<String, Flight>()

    /// The children of [parentId], within the budget. Never throws what the server threw: that ends in the background.
    suspend fun children(parentId: String): List<Node> {
        if (local(parentId)) return full(parentId)
        val atOnce = quick(parentId)
        // The car asking again because it was just told why: that reason, with no new attempt. Without this a call that
        // fails slower than the budget would be tried, announced and asked for again for as long as the folder is open.
        if (atOnce == null) told[parentId]?.takeIf { now() - it.at <= TOLD_MS }?.let { return it.nodes }
        // What is already known: what the tree can say with no request (no signal), else the last answer in this run.
        val known = atOnce ?: last[parentId]
        val flight = flight(parentId, known)
        if (known != null) return known
        withTimeoutOrNull(budgetMs) { flight.answer.await() }?.let { return it }
        // Not in time: the car gets the placeholder now and is told when the answer comes. The flag is set before the check, and
        // the handler reads it after completion, so an answer that lands right now is told once at least.
        flight.placeholderGiven.set(true)
        if (flight.answer.isCompleted && !flight.answer.isCancelled) tell(parentId, flight.answer.getCompleted())
        return placeholder()
    }

    /// The network changed: what was learned on the old one is dropped, and the next ask tries the server afresh.
    @Synchronized
    fun restart() {
        network++
        flights.clear()
        last.clear()
        told.clear()
    }

    private fun isReason(nodes: List<Node>) = nodes.isNotEmpty() && nodes.all { it.kind == NodeKind.INFO }

    private fun tell(parentId: String, nodes: List<Node>) {
        if (isReason(nodes)) told[parentId] = Told(nodes, now()) else told.remove(parentId)
        changed(parentId, nodes)
    }

    /// The one call to the server for [parentId]: callers that arrive while it runs share it (a car pages a long list one page
    /// at a time). It tells [changed] when its answer is not the one the car was given.
    @Synchronized
    private fun flight(parentId: String, given: List<Node>?): Flight {
        flights[parentId]?.let { if (it.answer.isActive) return it }
        val on = network
        val d = scope.async {
            val nodes = full(parentId)
            if (on == network) {
                // An answer that is only notes ("Can't reach...") is not kept, and takes the older copy with it.
                if (isReason(nodes)) last.remove(parentId) else last[parentId] = nodes
                if (given != null && nodes != given) tell(parentId, nodes)
            }
            nodes
        }
        val f = Flight(d)
        flights[parentId] = f
        d.invokeOnCompletion { e ->
            flights.remove(parentId, f)
            if (e == null && f.placeholderGiven.get() && on == network) tell(parentId, d.getCompleted())
        }
        return f
    }

    companion object {
        /// "within 2-3 seconds".
        const val DEFAULT_BUDGET_MS = 2_500L

        /// How long a reason just announced answers the car's next ask.
        const val TOLD_MS = 5_000L
    }
}
