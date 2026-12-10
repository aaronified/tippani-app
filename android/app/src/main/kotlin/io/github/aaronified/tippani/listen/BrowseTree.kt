package io.github.aaronified.tippani.listen

import org.json.JSONException
import org.json.JSONObject
import java.net.URLEncoder
import java.text.Normalizer
import java.util.concurrent.ConcurrentHashMap

/// The Android Auto browse tree: four tabs under the root, built from Audiobookshelf's routes.
///
///     root
///       Continue   items in progress, most recent first
///       Recent     the "recently added" shelf of each book library
///       Libraries  one folder per book library: Authors, Series, Collections, Discovery
///       Downloads  the books held offline (see [DownloadedBooksSource])
///
/// It answers with [Node]s and needs no Android types, so it runs in a JVM test. All calls go through
/// [AbsNet], the one place that refreshes tokens, so a 401 refreshes once there. When the server cannot be
/// reached, the last good listing answers from [BrowseCache]; with none, the answer is one info row, never an
/// error that would blank the car screen. A refused sign-in answers with the "Sign in on your phone" row.
class BrowseTree(
    private val net: AbsNet,
    private val account: () -> String?,
    private val labels: BrowseLabels,
    private val cache: BrowseCache,
    private val settings: () -> BrowseSettings = { BrowseSettings() },
    private val downloads: () -> DownloadedBooksSource = { DownloadedBooks.source },
    private val lastBook: () -> Node? = { null },
    /// Whether the phone has a network at all. Offline, the root is the Downloads folder itself.
    private val online: () -> Boolean = { true },
    private val now: () -> Long = System::currentTimeMillis,
) {
    /// The server could not give a listing and there is no copy. [signIn] says why: a refused sign-in.
    private class Unavailable(val signIn: Boolean) : Exception()

    /// A book as parsed from the server, before it becomes a row.
    private class Parsed(val node: Node, val addedAt: Double, val sequence: Double?)

    private val known = ConcurrentHashMap<String, Node>()

    private fun signInNode() = Node(BrowseIds.SIGN_IN, labels.signIn, kind = NodeKind.INFO)
    private fun unreachableNode() = Node(BrowseIds.UNREACHABLE, labels.unreachable, labels.unreachableHint, kind = NodeKind.INFO)

    /// Signed in through the Tippani server's gateway, or with the phone's own Audiobookshelf sign-in.
    private suspend fun signedIn(): Boolean = net.viaGateway() || (account() != null && net.connection() != null)

    // ---- the answers

    /// Every child of [parentId], unpaged. The caller pages it; the listing behind it is held for a few
    /// seconds, so paging does not ask the server again for each page.
    suspend fun children(parentId: String): List<Node> {
        if (parentId == BrowseIds.RECENT_ROOT) return listOfNotNull(lastBook())
        // What is on the phone needs no network, so nothing here waits for one (ADR-0084): the Downloads folder is the held
        // books and a library's four folders are fixed. Before this, both waited for the check of the Tippani server below.
        if (parentId == BrowseIds.DOWNLOADS) return downloads().books().map { downloaded(it) }
        if (isFixedFolder(parentId)) return load(parentId)
        // No signal, or a server that does not answer: the root IS the Downloads folder, whatever it holds, with a
        // first row saying what is wrong. Four tabs that cannot be filled, or a "Sign in" row (which is what an
        // unreachable server looks like from here), would hide the one thing that works.
        if (parentId == BrowseIds.ROOT) offlineRoot()?.let { return it }
        // No signal at all: no request is made. The last copy answers, or one row says why.
        if (parentId != BrowseIds.ROOT && !online()) return remembered(parentId) ?: listOf(Node(BrowseIds.NO_SIGNAL, labels.noSignal, labels.offlineHint, kind = NodeKind.INFO))
        if (!signedIn()) return if (parentId == BrowseIds.ROOT) listOf(signInNode()) else emptyList()
        return try {
            load(parentId)
        } catch (e: Unavailable) {
            listOf(if (e.signIn) signInNode() else unreachableNode())
        }
    }

    /// The Downloads folder as the root, led by why the rest is out of reach; null when nothing is out of reach (or
    /// the phone has no sign-in at all, where the "Sign in" row is the honest answer).
    private suspend fun offlineRoot(reason: suspend () -> GatewayReason? = { net.gatewayReason() }): List<Node>? {
        val why = when {
            !online() -> Node(BrowseIds.NO_SIGNAL, labels.noSignal, labels.offlineHint, kind = NodeKind.INFO)
            else -> when (reason()) {
                GatewayReason.TIPPANI_UNREACHABLE ->
                    Node(BrowseIds.TIPPANI_UNREACHABLE, labels.tippaniUnreachable, labels.offlineHint, kind = NodeKind.INFO)
                GatewayReason.ABS_UNREACHABLE ->
                    Node(BrowseIds.ABS_UNREACHABLE, labels.absUnreachable, labels.offlineHint, kind = NodeKind.INFO)
                else -> return null
            }
        }
        val held = downloads().books()
        return listOf(why) + if (held.isEmpty()) {
            listOf(Node(BrowseIds.NOTHING_DOWNLOADED, labels.nothingDownloaded, kind = NodeKind.INFO))
        } else {
            held.map { downloaded(it) }
        }
    }

    /// What can be said about [parentId] with no request at all (ADR-0084): the held copy of a tab, the four tabs for the root, or
    /// the Downloads folder as the root when the phone has no signal or the last check found the server out of reach. Null when
    /// nothing is known. The car is given this when the server has not answered in time, and when it has an answer for the same
    /// folder from before.
    suspend fun quick(parentId: String): List<Node>? = when (parentId) {
        BrowseIds.ROOT -> offlineRoot { net.gatewayReasonCached() }
            ?: if (net.viaGatewayCached() || (account() != null && net.connection() != null)) load(BrowseIds.ROOT) else listOf(signInNode())
        BrowseIds.CONTINUE -> cache.stale(cacheKey("continue"))
        BrowseIds.RECENT -> cache.stale(cacheKey("recent"))
        BrowseIds.LIBRARIES -> cache.stale(cacheKey("libraries"))
        else -> null
    }

    /// Whether [parentId] is answered from the phone alone: the resume row, the held books, and a library's fixed folders.
    fun needsNoNetwork(parentId: String): Boolean =
        parentId == BrowseIds.RECENT_ROOT || parentId == BrowseIds.DOWNLOADS || isFixedFolder(parentId)

    private fun isFixedFolder(parentId: String) = parentId.startsWith("lib:") && !parentId.contains(BrowseIds.LETTER)

    /// The last good listing of a folder with no request, for a phone with no signal.
    private fun remembered(parentId: String): List<Node>? = when (parentId) {
        BrowseIds.CONTINUE -> cache.stale(cacheKey("continue"))
        BrowseIds.RECENT -> cache.stale(cacheKey("recent"))
        BrowseIds.LIBRARIES -> cache.stale(cacheKey("libraries"))
        else -> null
    }

    private fun cacheKey(key: String) = "${account().orEmpty()}|${net.serverUrl().orEmpty()}|$key"

    /// One node by id, for `onGetItem`. Null when it is not a thing the tree knows.
    suspend fun item(mediaId: String): Node? {
        when (mediaId) {
            BrowseIds.ROOT, BrowseIds.RECENT_ROOT -> return Node(mediaId, labels.root)
            BrowseIds.CONTINUE -> return Node(mediaId, labels.tabContinue)
            BrowseIds.RECENT -> return Node(mediaId, labels.tabRecent)
            BrowseIds.LIBRARIES -> return Node(mediaId, labels.tabLibraries)
            BrowseIds.DOWNLOADS -> return Node(mediaId, labels.tabDownloads)
        }
        known[mediaId]?.let { return it }
        if (mediaId.startsWith("list:")) {
            val p = mediaId.substringBefore(BrowseIds.LETTER).split(':')
            val title = when (p.getOrNull(2)) {
                "authors" -> labels.authors
                "series" -> labels.series
                "collections" -> labels.collections
                "discovery" -> labels.discovery
                else -> return null
            }
            return Node(mediaId, title)
        }
        val bookId = BrowseIds.bookId(mediaId) ?: return null
        downloads().books().firstOrNull { it.id == bookId }?.let { return downloaded(it) }
        if (!signedIn()) return null
        return try {
            parseItem(json("/api/items/$bookId"), emptyMap())?.node?.also { known[it.id] = it }
        } catch (e: AbsError) {
            null
        }
    }

    /// The first page of titles and series from each book library for [query]. Empty when there is no
    /// answer: a search that fails says nothing rather than putting a row in the results.
    suspend fun search(query: String): List<Node> {
        val q = query.trim()
        if (q.isEmpty() || !signedIn()) return emptyList()
        return try {
            listed("search:${q.lowercase()}", persist = false) {
                val progress = progressMap()
                val books = ArrayList<Node>()
                val series = ArrayList<Node>()
                for (lib in libraryIds()) {
                    val j = json("/api/libraries/$lib/search?limit=${SEARCH_LIMIT}&q=${enc(q)}")
                    j.optJSONArray("book")?.let { a ->
                        for (i in 0 until a.length()) {
                            val item = a.optJSONObject(i)?.optJSONObject("libraryItem") ?: continue
                            parseItem(item, progress)?.let { books.add(it.node) }
                        }
                    }
                    j.optJSONArray("series")?.let { a ->
                        for (i in 0 until a.length()) {
                            val s = a.optJSONObject(i) ?: continue
                            val ser = s.optJSONObject("series") ?: continue
                            val id = str(ser, "id")
                            if (id.isEmpty()) continue
                            val n = s.optJSONArray("books")?.length() ?: 0
                            series.add(
                                Node(BrowseIds.series(lib, id), str(ser, "name"), labels.books(n), artwork(firstBookId(s.optJSONArray("books")))),
                            )
                        }
                    }
                }
                remember(books)
                remember(series)
                books + series
            }
        } catch (e: Unavailable) {
            emptyList()
        }
    }

    /// The book a voice request names: the first title that contains [query], else the first title found.
    /// A blank query ("play my audiobook") takes the most recent book in progress.
    suspend fun bestMatch(query: String): Node? {
        val q = query.trim()
        if (q.isEmpty()) return children(BrowseIds.CONTINUE).firstOrNull { it.kind == NodeKind.BOOK }
        val books = search(q).filter { it.kind == NodeKind.BOOK }
        return books.firstOrNull { it.title.contains(q, ignoreCase = true) } ?: books.firstOrNull()
    }

    // ---- loading one parent

    private suspend fun load(parentId: String): List<Node> {
        when (parentId) {
            BrowseIds.ROOT -> return listOf(
                Node(BrowseIds.CONTINUE, labels.tabContinue),
                Node(BrowseIds.RECENT, labels.tabRecent),
                Node(BrowseIds.LIBRARIES, labels.tabLibraries),
                Node(BrowseIds.DOWNLOADS, labels.tabDownloads),
            )
            BrowseIds.CONTINUE -> return continueBooks()
            BrowseIds.RECENT -> return recentBooks()
            BrowseIds.LIBRARIES -> return libraries()
            BrowseIds.DOWNLOADS -> return downloads().books().map { downloaded(it) }
        }
        val base = parentId.substringBefore(BrowseIds.LETTER)
        val letter = if (parentId.contains(BrowseIds.LETTER)) parentId.substringAfter(BrowseIds.LETTER) else null
        val p = base.split(':')
        return when (p[0]) {
            "lib" -> p.getOrNull(1)?.let { libraryFolders(it) } ?: emptyList()
            "list" -> {
                val lib = p.getOrNull(1) ?: return emptyList()
                when (p.getOrNull(2)) {
                    "authors" -> grouped(base, letter) { authors(lib) }
                    "series" -> grouped(base, letter) { seriesList(lib) }
                    "collections" -> grouped(base, letter) { collections(lib) }
                    "discovery" -> discovery(lib)
                    else -> emptyList()
                }
            }
            "author" -> if (p.size >= 3) grouped(base, letter) { authorBooks(p[1], p[2]) } else emptyList()
            "series" -> if (p.size >= 3) seriesBooks(p[1], p[2]) else emptyList()
            "coll" -> if (p.size >= 2) collectionBooks(p[1], p.last()) else emptyList()
            else -> emptyList()
        }
    }

    /// Sorts a long list by title and, above the drawdown limit, answers first-letter folders instead of the
    /// rows; with a [letter] it answers that letter's rows.
    private suspend fun grouped(base: String, letter: String?, source: suspend () -> List<Node>): List<Node> {
        val all = source().sortedBy { it.title.lowercase() }
        if (letter != null) return all.filter { letterOf(it.title) == letter }
        if (all.size <= settings().drawdownLimit) return all
        return all.groupBy { letterOf(it.title) }.toSortedMap()
            .map { (l, rows) -> Node(base + BrowseIds.LETTER + l, l, labels.items(rows.size)) }
    }

    // ---- the tabs

    private fun libraryNodesOf(j: JSONObject): List<Node> {
        val a = j.optJSONArray("libraries") ?: throw AbsError(AbsFailure.SERVER)
        val out = ArrayList<Node>()
        for (i in 0 until a.length()) {
            val l = a.optJSONObject(i) ?: continue
            if (str(l, "mediaType") != "book") continue
            val id = str(l, "id")
            if (id.isNotEmpty()) out.add(Node(BrowseIds.library(id), str(l, "name").ifEmpty { id }))
        }
        return out
    }

    private suspend fun libraries(): List<Node> = listed("libraries") { libraryNodesOf(json("/api/libraries")) }.also { remember(it) }

    private suspend fun libraryIds(): List<String> = libraries().map { it.id.removePrefix("lib:") }

    private suspend fun libraryFolders(lib: String): List<Node> = listOf(
        Node(BrowseIds.list(lib, "authors"), labels.authors),
        Node(BrowseIds.list(lib, "series"), labels.series),
        Node(BrowseIds.list(lib, "collections"), labels.collections),
        Node(BrowseIds.list(lib, "discovery"), labels.discovery),
    )

    private suspend fun continueBooks(): List<Node> = listed("continue") {
        val progress = progressMap()
        val j = json("/api/me/items-in-progress")
        val a = j.optJSONArray("libraryItems") ?: throw AbsError(AbsFailure.SERVER)
        val rows = ArrayList<Pair<Double, Node>>()
        for (i in 0 until a.length()) {
            val item = a.optJSONObject(i) ?: continue
            val parsed = parseItem(item, progress) ?: continue
            rows.add(item.optDouble("progressLastUpdate", 0.0) to parsed.node)
        }
        rows.sortedByDescending { it.first }.map { it.second }.also { remember(it) }
    }

    private suspend fun recentBooks(): List<Node> = listed("recent") {
        val progress = progressMap()
        val all = ArrayList<Parsed>()
        for (lib in libraryIds()) all.addAll(shelf(lib, "recently-added", progress))
        all.sortedByDescending { it.addedAt }.map { it.node }.also { remember(it) }
    }

    private suspend fun discovery(lib: String): List<Node> = listed("discovery:$lib") {
        shelf(lib, "discover", progressMap()).map { it.node }.also { remember(it) }
    }

    /// The books of one personalised shelf (`recently-added`, `discover`, ...) of a library.
    private suspend fun shelf(lib: String, shelfId: String, progress: Map<String, Double>): List<Parsed> {
        val shelves = try {
            org.json.JSONArray(net.get("/api/libraries/$lib/personalized"))
        } catch (e: JSONException) {
            throw AbsError(AbsFailure.SERVER)
        }
        for (i in 0 until shelves.length()) {
            val s = shelves.optJSONObject(i) ?: continue
            if (str(s, "id") != shelfId) continue
            val entities = s.optJSONArray("entities") ?: return emptyList()
            return (0 until entities.length()).mapNotNull { k -> entities.optJSONObject(k)?.let { parseItem(it, progress) } }
        }
        return emptyList()
    }

    // ---- inside a library

    private suspend fun authors(lib: String): List<Node> = listed("authors:$lib") {
        val a = json("/api/libraries/$lib/authors").optJSONArray("authors") ?: throw AbsError(AbsFailure.SERVER)
        (0 until a.length()).mapNotNull { i ->
            val au = a.optJSONObject(i) ?: return@mapNotNull null
            val id = str(au, "id")
            if (id.isEmpty()) null else Node(BrowseIds.author(lib, id), str(au, "name").ifEmpty { id }, labels.books(au.optInt("numBooks")))
        }
    }

    private suspend fun seriesList(lib: String): List<Node> = listed("serieslist:$lib") {
        pages("/api/libraries/$lib/series?sort=name&minified=1") { s ->
            val id = str(s, "id")
            if (id.isEmpty()) {
                null
            } else {
                val books = s.optJSONArray("books")
                Node(BrowseIds.series(lib, id), str(s, "name").ifEmpty { id }, labels.books(books?.length() ?: 0), artwork(firstBookId(books)))
            }
        }
    }

    private suspend fun collections(lib: String): List<Node> = listed("collections:$lib") {
        val j = json("/api/libraries/$lib/collections")
        val a = j.optJSONArray("results") ?: j.optJSONArray("collections") ?: throw AbsError(AbsFailure.SERVER)
        (0 until a.length()).mapNotNull { i ->
            val c = a.optJSONObject(i) ?: return@mapNotNull null
            val id = str(c, "id")
            val books = c.optJSONArray("books")
            if (id.isEmpty()) null else Node(BrowseIds.collection(lib, id), str(c, "name").ifEmpty { id }, labels.books(books?.length() ?: 0), artwork(firstBookId(books)))
        }
    }

    private suspend fun authorBooks(lib: String, author: String): List<Node> = listed("authorbooks:$lib:$author") {
        val progress = progressMap()
        pages("/api/libraries/$lib/items?sort=media.metadata.title&minified=1&filter=authors.${enc(base64(author))}") { parseItem(it, progress)?.node }
            .also { remember(it) }
    }

    /// Books of a series in sequence order, titled "N. Title". A book with no sequence goes last.
    private suspend fun seriesBooks(lib: String, series: String): List<Node> {
        val asc = settings().seriesAscending
        return listed("seriesbooks:$lib:$series:${if (asc) "asc" else "desc"}") {
            val progress = progressMap()
            val parsed = ArrayList<Parsed>()
            pages("/api/libraries/$lib/items?sort=media.metadata.title&minified=1&filter=series.${enc(base64(series))}") { item ->
                parseItem(item, progress)?.also { parsed.add(it) }
                null
            }
            val withSeq = parsed.filter { it.sequence != null }.sortedWith(compareBy<Parsed> { it.sequence }.thenBy { it.node.title.lowercase() })
            val without = parsed.filter { it.sequence == null }.sortedBy { it.node.title.lowercase() }
            val ordered = (if (asc) withSeq else withSeq.reversed()) + without
            ordered.map { p ->
                p.sequence?.let { p.node.copy(title = "${sequenceText(it)}. ${p.node.title}") } ?: p.node
            }
            // Not remembered: the title carries the number, and the plain title is what other lists keep.
        }
    }

    private suspend fun collectionBooks(lib: String, collection: String): List<Node> = listed("collbooks:$lib:$collection") {
        val progress = progressMap()
        val a = json("/api/collections/$collection").optJSONArray("books") ?: throw AbsError(AbsFailure.SERVER)
        (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { parseItem(it, progress)?.node } }.also { remember(it) }
    }

    // ---- plumbing

    /// The listing under [key] from the server, or the last good copy when the server cannot answer. A
    /// refused sign-in does not fall back: it raises [Unavailable] with `signIn`.
    private suspend fun listed(key: String, persist: Boolean = true, load: suspend () -> List<Node>): List<Node> {
        val k = cacheKey(key)
        cache.fresh(k)?.let { return it }
        // No signal: no request. The last copy answers, or the listing is out of reach, as for a server that does not answer.
        if (!online()) {
            cache.stale(k)?.let { return it }
            throw Unavailable(false)
        }
        try {
            val nodes = load()
            cache.put(k, nodes, persist)
            return nodes
        } catch (e: AbsError) {
            if (e.failure == AbsFailure.UNAUTHORISED) throw Unavailable(true)
            cache.stale(k)?.let { return it }
            throw Unavailable(false)
        } catch (e: Unavailable) {
            // A listing this one is built from (the library list) was missing.
            if (e.signIn) throw e
            cache.stale(k)?.let { return it }
            throw e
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

    private fun artwork(itemId: String?): String? {
        if (itemId.isNullOrEmpty()) return null
        val url = net.serverUrl() ?: return null
        return "$url/api/items/$itemId/cover?width=400&format=webp"
    }

    private fun firstBookId(books: org.json.JSONArray?): String? =
        books?.optJSONObject(0)?.let { str(it, "id") }?.ifEmpty { null }

    private fun downloaded(b: BrowseBook) = Node(
        b.id, b.title, b.author.ifEmpty { null }, b.coverUrl ?: artwork(b.id), NodeKind.BOOK,
        b.progress?.takeIf { it > 0 }, b.durationSeconds,
    )

    /// A book from a (minified) library item. Null for a podcast or an item with no id.
    private fun parseItem(j: JSONObject, progress: Map<String, Double>): Parsed? {
        val id = str(j, "id")
        if (id.isEmpty()) return null
        if (str(j, "mediaType") == "podcast" || j.has("recentEpisode")) return null
        val media = j.optJSONObject("media")
        val meta = media?.optJSONObject("metadata")
        val title = meta?.let { str(it, "title") }.orEmpty().ifEmpty { id }
        val author = meta?.let { str(it, "authorName") }.orEmpty()
        val share = progress[id]?.takeIf { it > 0 }
        val duration = media?.optDouble("duration", 0.0)?.takeIf { it > 0 }
        val node = Node(id, title, author.ifEmpty { null }, artwork(id), NodeKind.BOOK, share, duration)
        return Parsed(node, j.optDouble("addedAt", 0.0), sequenceOf(j, meta))
    }

    /// The place of a book in its series: `seriesSequence`, else the series entry of the metadata, else the
    /// "#3" the server puts after the series name.
    private fun sequenceOf(item: JSONObject, meta: JSONObject?): Double? {
        fun num(v: Any?): Double? = when (v) {
            is Number -> v.toDouble()
            is String -> v.trim().toDoubleOrNull()
            else -> null
        }
        item.opt("seriesSequence")?.let { num(it) }?.let { return it }
        val s = meta?.opt("series")
        if (s is JSONObject) num(s.opt("sequence"))?.let { return it }
        if (s is org.json.JSONArray) s.optJSONObject(0)?.let { o -> num(o.opt("sequence"))?.let { return it } }
        val name = meta?.let { str(it, "seriesName") }.orEmpty()
        return Regex("#\\s*([0-9]+(?:\\.[0-9]+)?)\\s*$").find(name)?.groupValues?.get(1)?.toDoubleOrNull()
    }

    companion object {
        private const val PAGE = 500
        private const val MAX_PAGES = 20
        private const val SEARCH_LIMIT = 20
        private const val PROGRESS_TTL_MS = 30_000L

        /// "3" for 3.0, "3.5" for 3.5.
        fun sequenceText(v: Double): String = if (v == Math.floor(v) && !v.isInfinite()) v.toLong().toString() else v.toString()

        /// The group a title sorts under: its first letter, upper case and without accents, or "#".
        fun letterOf(title: String): String {
            val first = title.trim().firstOrNull() ?: return "#"
            val base = Normalizer.normalize(first.toString(), Normalizer.Form.NFD).firstOrNull() ?: first
            return if (Character.isLetter(base)) base.uppercaseChar().toString() else "#"
        }

        private fun enc(s: String): String = URLEncoder.encode(s, "UTF-8")

        /// Standard base64, which Audiobookshelf's `filter=authors.<id>` and `series.<id>` expect. Written out
        /// because android.util.Base64 does not exist on the JVM a test runs on.
        fun base64(text: String): String {
            val chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
            val b = text.toByteArray(Charsets.UTF_8)
            val sb = StringBuilder()
            var i = 0
            while (i < b.size) {
                val b0 = b[i].toInt() and 0xff
                val b1 = if (i + 1 < b.size) b[i + 1].toInt() and 0xff else -1
                val b2 = if (i + 2 < b.size) b[i + 2].toInt() and 0xff else -1
                sb.append(chars[b0 shr 2])
                sb.append(chars[((b0 and 3) shl 4) or (if (b1 < 0) 0 else b1 shr 4)])
                sb.append(if (b1 < 0) '=' else chars[((b1 and 15) shl 2) or (if (b2 < 0) 0 else b2 shr 6)])
                sb.append(if (b2 < 0) '=' else chars[b2 and 63])
                i += 3
            }
            return sb.toString()
        }

        private fun str(j: JSONObject, key: String): String = if (j.isNull(key)) "" else j.optString(key)
    }
}
