package io.github.aaronified.tippani.listen

import org.json.JSONException
import org.json.JSONObject
import java.net.URLEncoder
import java.util.concurrent.ConcurrentHashMap

/// The Android Auto browse tree: two tabs under the root, Downloads first so that it is what opens (ADR-0161).
///
///     root
///       Downloads  the books held offline (see [DownloadedBooksSource]), answered from the phone alone
///       Library    every book of every book library in one list, sorted by title, only while the server answers
///
/// Voice requests and the resume row are answered here too, though neither is a tab.
///
/// It answers with [Node]s and needs no Android types, so it runs in a JVM test. All calls go through
/// [AbsNet], the one place that refreshes tokens, so a 401 refreshes once there. When the Library cannot be
/// read, the answer is one info row saying why, never an error that would blank the car screen.
class BrowseTree(
    private val net: AbsNet,
    private val account: () -> String?,
    private val labels: BrowseLabels,
    private val cache: BrowseCache,
    private val downloads: () -> DownloadedBooksSource = { DownloadedBooks.source },
    private val lastBook: () -> Node? = { null },
    /// Whether the phone has a network at all. With none, the Library makes no request.
    private val online: () -> Boolean = { true },
    private val now: () -> Long = System::currentTimeMillis,
) {
    /// The server could not give a listing and there is no copy. [signIn] says why: a refused sign-in; [network]: no answer.
    private class Unavailable(val signIn: Boolean, val network: Boolean = false) : Exception()

    private val known = ConcurrentHashMap<String, Node>()

    private fun signInNode() = Node(BrowseIds.SIGN_IN, labels.signIn, kind = NodeKind.INFO)
    private fun noSignalNode() = Node(BrowseIds.NO_SIGNAL, labels.noSignal, labels.unreachableHint, kind = NodeKind.INFO)

    /// Signed in through the Tippani server's gateway, or with the phone's own Audiobookshelf sign-in.
    private suspend fun signedIn(): Boolean = net.viaGateway() || (account() != null && net.connection() != null)

    // ---- the answers

    /// Every child of [parentId], unpaged. The caller pages it; the listing behind it is held for a few
    /// seconds, so paging does not ask the server again for each page.
    suspend fun children(parentId: String): List<Node> = when {
        parentId == BrowseIds.RECENT_ROOT -> listOfNotNull(lastBook())
        // The two tabs, and what is on the phone: neither needs a network, so nothing here waits for one (ADR-0084).
        parentId == BrowseIds.ROOT -> listOf(
            Node(BrowseIds.DOWNLOADS, labels.tabDownloads),
            Node(BrowseIds.LIBRARY, labels.tabLibrary),
        )
        parentId == BrowseIds.DOWNLOADS -> downloads().books().map { downloaded(it) }
        isLibrary(parentId) -> library(parentId)
        else -> emptyList()
    }

    /// What can be said about [parentId] with no request at all (ADR-0084): that the phone has no signal. Null otherwise.
    fun quick(parentId: String): List<Node>? = if (isLibrary(parentId) && !online()) listOf(noSignalNode()) else null

    /// Whether [parentId] is answered from the phone alone: the resume row, the two tabs and the held books.
    fun needsNoNetwork(parentId: String): Boolean =
        parentId == BrowseIds.RECENT_ROOT || parentId == BrowseIds.ROOT || parentId == BrowseIds.DOWNLOADS

    /// The Library tab, or one of the rows that continue it.
    fun isLibrary(parentId: String): Boolean = parentId == BrowseIds.LIBRARY || BrowseIds.libraryPart(parentId) != null

    private fun cacheKey(key: String) = "${account().orEmpty()}|${net.serverUrl().orEmpty()}|$key"

    /// One node by id, for `onGetItem`. Null when it is not a thing the tree knows.
    suspend fun item(mediaId: String): Node? {
        when (mediaId) {
            BrowseIds.ROOT, BrowseIds.RECENT_ROOT -> return Node(mediaId, labels.root)
            BrowseIds.DOWNLOADS -> return Node(mediaId, labels.tabDownloads)
        }
        if (isLibrary(mediaId)) return Node(mediaId, labels.tabLibrary)
        known[mediaId]?.let { return it }
        val bookId = BrowseIds.bookId(mediaId) ?: return null
        downloads().books().firstOrNull { it.id == bookId }?.let { return downloaded(it) }
        if (!signedIn()) return null
        return try {
            parseItem(json("/api/items/$bookId"), emptyMap())?.also { known[it.id] = it }
        } catch (e: AbsError) {
            null
        }
    }

    /// The first page of titles from each book library for [query]. Empty when there is no
    /// answer: a search that fails says nothing rather than putting a row in the results.
    suspend fun search(query: String): List<Node> {
        val q = query.trim()
        if (q.isEmpty() || !signedIn()) return emptyList()
        return try {
            listed("search:${q.lowercase()}", persist = false) {
                val progress = progressMap()
                val books = ArrayList<Node>()
                for (lib in libraryIds()) {
                    val j = json("/api/libraries/$lib/search?limit=${SEARCH_LIMIT}&q=${enc(q)}")
                    j.optJSONArray("book")?.let { a ->
                        for (i in 0 until a.length()) {
                            val item = a.optJSONObject(i)?.optJSONObject("libraryItem") ?: continue
                            parseItem(item, progress)?.let { books.add(it) }
                        }
                    }
                }
                remember(books)
                books
            }
        } catch (e: Unavailable) {
            emptyList()
        }
    }

    /// The book a voice request names: the first title that contains [query], else the first title found.
    /// A blank query ("play my audiobook") takes the most recent book in progress.
    suspend fun bestMatch(query: String): Node? {
        val q = query.trim()
        if (q.isEmpty()) return inProgress().firstOrNull { it.kind == NodeKind.BOOK }
        val books = search(q)
        return books.firstOrNull { it.title.contains(q, ignoreCase = true) } ?: books.firstOrNull()
    }

    // ---- the Library

    /// Every book in one list, or why there is none. A list too long for one answer to the car ([PART]) goes on in rows at
    /// its foot that hold the rest, in the same order: Media3 cuts an answer at 256 KB and says nothing (ADR-0161).
    private suspend fun library(parentId: String): List<Node> {
        if (!online()) return listOf(noSignalNode())
        if (!signedIn()) return listOf(whyNot(signIn = true))
        val all = try {
            allBooks()
        } catch (e: Unavailable) {
            return listOf(whyNot(e.signIn, e.network))
        }
        val part = BrowseIds.libraryPart(parentId)
        if (part != null) return all.drop(part * PART).take(PART)
        if (all.size <= PART) return all
        return all.take(PART) + (PART until all.size step PART).map { from ->
            Node(BrowseIds.libraryPartId(from / PART), labels.booksRange(from + 1, minOf(from + PART, all.size)), all[from].title)
        }
    }

    /// The row that says what is wrong. The server's own reason comes first: an unreachable server looks like a
    /// missing sign-in from here.
    private suspend fun whyNot(signIn: Boolean, network: Boolean = false): Node {
        if (!online()) return noSignalNode()
        val tippani = Node(BrowseIds.TIPPANI_UNREACHABLE, labels.tippaniUnreachable, labels.unreachableHint, kind = NodeKind.INFO)
        return when (net.gatewayReason()) {
            GatewayReason.TIPPANI_UNREACHABLE -> tippani
            GatewayReason.ABS_UNREACHABLE -> Node(BrowseIds.ABS_UNREACHABLE, labels.absUnreachable, kind = NodeKind.INFO)
            else -> when {
                signIn -> signInNode()
                // The last check said the server was there, and now it does not answer.
                network && net.viaGatewayCached() -> tippani
                else -> Node(BrowseIds.UNREACHABLE, labels.unreachable, labels.unreachableHint, kind = NodeKind.INFO)
            }
        }
    }

    /// Never from an old copy: these books are shown only when the server has just answered.
    private suspend fun allBooks(): List<Node> = listed("books", persist = false, fallBack = false) {
        val progress = progressMap()
        val all = ArrayList<Node>()
        for (lib in libraryIds()) {
            all.addAll(pages("/api/libraries/$lib/items?sort=media.metadata.title&minified=1") { parseItem(it, progress) })
        }
        all.sortedBy { it.title.lowercase() }.also { remember(it) }
    }

    // ---- what the Library and voice are built from

    private fun libraryNodesOf(j: JSONObject): List<Node> {
        val a = j.optJSONArray("libraries") ?: throw AbsError(AbsFailure.SERVER)
        val out = ArrayList<Node>()
        for (i in 0 until a.length()) {
            val l = a.optJSONObject(i) ?: continue
            if (str(l, "mediaType") != "book") continue
            val id = str(l, "id")
            if (id.isNotEmpty()) out.add(Node(id, str(l, "name").ifEmpty { id }))
        }
        return out
    }

    private suspend fun libraryIds(): List<String> = listed("booklibraries") { libraryNodesOf(json("/api/libraries")) }.map { it.id }

    /// The books in progress, for "play my audiobook". With no signal the last copy answers.
    private suspend fun inProgress(): List<Node> {
        if (!online()) return cache.stale(cacheKey("continue")).orEmpty()
        if (!signedIn()) return emptyList()
        return try {
            continueBooks()
        } catch (e: Unavailable) {
            emptyList()
        }
    }

    private suspend fun continueBooks(): List<Node> = listed("continue") {
        val progress = progressMap()
        val j = json("/api/me/items-in-progress")
        val a = j.optJSONArray("libraryItems") ?: throw AbsError(AbsFailure.SERVER)
        val rows = ArrayList<Pair<Double, Node>>()
        for (i in 0 until a.length()) {
            val item = a.optJSONObject(i) ?: continue
            val parsed = parseItem(item, progress) ?: continue
            rows.add(item.optDouble("progressLastUpdate", 0.0) to parsed)
        }
        rows.sortedByDescending { it.first }.map { it.second }.also { remember(it) }
    }

    // ---- plumbing

    /// The listing under [key] from the server, or with [fallBack] the last good copy when the server cannot answer. A
    /// refused sign-in does not fall back: it raises [Unavailable] with `signIn`.
    private suspend fun listed(key: String, persist: Boolean = true, fallBack: Boolean = true, load: suspend () -> List<Node>): List<Node> {
        val k = cacheKey(key)
        cache.fresh(k)?.let { return it }
        fun copy() = if (fallBack) cache.stale(k) else null
        // No signal: no request. The last copy answers, or the listing is out of reach, as for a server that does not answer.
        if (!online()) return copy() ?: throw Unavailable(false, true)
        try {
            val nodes = load()
            cache.put(k, nodes, persist)
            return nodes
        } catch (e: AbsError) {
            if (e.failure == AbsFailure.UNAUTHORISED) throw Unavailable(true)
            return copy() ?: throw Unavailable(false, e.failure == AbsFailure.NETWORK)
        } catch (e: Unavailable) {
            // A listing this one is built from (the library list) was missing.
            if (e.signIn) throw e
            return copy() ?: throw e
        }
    }

    private suspend fun json(path: String): JSONObject = try {
        JSONObject(net.get(path))
    } catch (e: JSONException) {
        throw AbsError(AbsFailure.SERVER)
    }

    /// Every row of a paged route (`results` and `total`), 500 a page, up to a sane cap.
    private suspend fun pages(path: String, row: (JSONObject) -> Node?): List<Node> {
        val out = ArrayList<Node>()
        var page = 0
        while (page < MAX_PAGES) {
            val j = json("$path&limit=$PAGE&page=$page")
            val a = j.optJSONArray("results") ?: throw AbsError(AbsFailure.SERVER)
            for (i in 0 until a.length()) a.optJSONObject(i)?.let { o -> row(o)?.let { out.add(it) } }
            page++
            val total = j.optInt("total", a.length())
            if (a.length() == 0 || page * PAGE >= total) break
        }
        return out
    }

    private var progressAt = 0L
    private var progressMap: Map<String, Double> = emptyMap()

    /// Played share per library item, from `GET /api/me`. A failure keeps the last map: the list that asked
    /// for it reports the real failure.
    private suspend fun progressMap(): Map<String, Double> {
        if (progressAt != 0L && now() - progressAt <= PROGRESS_TTL_MS) return progressMap
        try {
            val a = json("/api/me").optJSONArray("mediaProgress")
            val m = HashMap<String, Double>()
            if (a != null) {
                for (i in 0 until a.length()) {
                    val p = a.optJSONObject(i) ?: continue
                    if (p.has("episodeId") && !p.isNull("episodeId")) continue
                    val id = str(p, "libraryItemId")
                    if (id.isEmpty()) continue
                    val duration = p.optDouble("duration", 0.0)
                    val share = when {
                        p.optBoolean("isFinished") -> 1.0
                        p.has("progress") -> p.optDouble("progress", 0.0)
                        duration > 0 -> p.optDouble("currentTime", 0.0) / duration
                        else -> 0.0
                    }
                    m[id] = share.coerceIn(0.0, 1.0)
                }
            }
            progressMap = m
            progressAt = now()
        } catch (e: AbsError) {
            // Keep the old map.
        }
        return progressMap
    }

    private fun remember(nodes: List<Node>) {
        for (n in nodes) known[n.id] = n
    }

    /// The cover's own address, which the player and the widget keep. The car is given [ListedBooks]'s instead.
    private fun artwork(itemId: String): String? {
        val url = net.serverUrl() ?: return null
        return "$url/api/items/$itemId/cover?width=400&format=webp"
    }

    private fun downloaded(b: BrowseBook) = Node(
        b.id, b.title, b.author.ifEmpty { null }, b.coverUrl ?: artwork(b.id), NodeKind.BOOK,
        b.progress?.takeIf { it > 0 }, b.durationSeconds,
    )

    /// A book from a (minified) library item. Null for a podcast or an item with no id.
    private fun parseItem(j: JSONObject, progress: Map<String, Double>): Node? {
        val id = str(j, "id")
        if (id.isEmpty()) return null
        if (str(j, "mediaType") == "podcast" || j.has("recentEpisode")) return null
        val media = j.optJSONObject("media")
        val meta = media?.optJSONObject("metadata")
        val title = meta?.let { str(it, "title") }.orEmpty().ifEmpty { id }
        val author = meta?.let { str(it, "authorName") }.orEmpty()
        val share = progress[id]?.takeIf { it > 0 }
        val duration = media?.optDouble("duration", 0.0)?.takeIf { it > 0 }
        return Node(id, title, author.ifEmpty { null }, artwork(id), NodeKind.BOOK, share, duration)
    }

    companion object {
        /// How many books one answer to the car holds. A row is about 600 to 900 bytes there, against Media3's 256 KB.
        const val PART = 250

        private const val PAGE = 500
        private const val MAX_PAGES = 20
        private const val SEARCH_LIMIT = 20
        private const val PROGRESS_TTL_MS = 30_000L

        private fun enc(s: String): String = URLEncoder.encode(s, "UTF-8")

        private fun str(j: JSONObject, key: String): String = if (j.isNull(key)) "" else j.optString(key)
    }
}
