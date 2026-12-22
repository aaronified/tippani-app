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
/// known (the last answer for that folder, the folders that need no network, or one "Loading" row) and the call to the server
/// is NOT cancelled: when it finishes, [changed] is told, and the service calls `notifyChildrenChanged` so the car asks again.
///
/// A folder that was answered before is answered from that copy at once, and refreshed behind it, so the second open is
/// instant: stale-while-revalidate. A folder that needs no network ([local]: Downloads, the resume row, a library's four fixed
/// folders) is answered directly and never waits on anything else.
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
) {
    /// One call to the server for one folder. [placeholderGiven] is set when a caller was answered with the placeholder: that
    /// caller must be told when the real answer arrives.
    private class Flight(val answer: Deferred<List<Node>>) {
        val placeholderGiven = AtomicBoolean(false)
    }

    private val last = ConcurrentHashMap<String, List<Node>>()
    private val flights = ConcurrentHashMap<String, Flight>()

    /// The children of [parentId], within the budget. Never throws what the server threw: that ends in the background.
    suspend fun children(parentId: String): List<Node> {
        if (local(parentId)) return full(parentId)
        // What is already known: the last answer in this run, else what the tree can give with no request (its disk copy, or
        // the four tabs).
        val known = last[parentId] ?: quick(parentId)
        val flight = flight(parentId, known)
        if (known != null) return known
        withTimeoutOrNull(budgetMs) { flight.answer.await() }?.let { return it }
        // Not in time: the car gets the placeholder now and is told when the answer comes. The flag is set before the check, and
        // the handler reads it after completion, so an answer that lands right now is told once at least.
        flight.placeholderGiven.set(true)
        if (flight.answer.isCompleted && !flight.answer.isCancelled) changed(parentId, flight.answer.getCompleted())
        return placeholder()
    }

    /// The one call to the server for [parentId]: callers that arrive while it runs share it (a car pages a long list one page
    /// at a time). It tells [changed] when its answer is not the one the car was given.
    @Synchronized
    private fun flight(parentId: String, given: List<Node>?): Flight {
        flights[parentId]?.let { if (it.answer.isActive) return it }
        val d = scope.async {
            val nodes = full(parentId)
            // An answer that is only notes ("Can't reach...") is not worth keeping for next time: the next open asks again.
            if (nodes.any { it.kind != NodeKind.INFO }) last[parentId] = nodes
            if (given != null && nodes != given) changed(parentId, nodes)
            nodes
        }
        val f = Flight(d)
        flights[parentId] = f
        d.invokeOnCompletion { e ->
            flights.remove(parentId, f)
            if (e == null && f.placeholderGiven.get()) changed(parentId, d.getCompleted())
        }
        return f
    }

    companion object {
        /// "within 2-3 seconds".
        const val DEFAULT_BUDGET_MS = 2_500L
    }
}
