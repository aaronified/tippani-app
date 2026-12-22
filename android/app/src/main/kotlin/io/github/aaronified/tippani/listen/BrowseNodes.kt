package io.github.aaronified.tippani.listen

import org.json.JSONObject

/// What a browse node is. A folder opens, a book plays, an info line only says something (for example
/// "Sign in on your phone") and does neither.
enum class NodeKind { FOLDER, BOOK, INFO }

/// One row of the Android Auto browse tree, with no Android types so a JVM test can read it. [BrowseMedia]
/// turns it into a Media3 `MediaItem`.
///
/// For a book, [subtitle] is the author and [id] is the Audiobookshelf library item id. [progress] is the
/// played share from 0 to 1, or null when the book has not been started.
data class Node(
    val id: String,
    val title: String,
    val subtitle: String? = null,
    val artworkUrl: String? = null,
    val kind: NodeKind = NodeKind.FOLDER,
    val progress: Double? = null,
    val durationSeconds: Double? = null,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("title", title).put("subtitle", subtitle ?: JSONObject.NULL)
        .put("art", artworkUrl ?: JSONObject.NULL).put("kind", kind.name)
        .put("progress", progress ?: JSONObject.NULL).put("duration", durationSeconds ?: JSONObject.NULL)

    companion object {
        fun fromJson(j: JSONObject): Node = Node(
            id = j.optString("id"),
            title = j.optString("title"),
            subtitle = if (j.isNull("subtitle")) null else j.optString("subtitle"),
            artworkUrl = if (j.isNull("art")) null else j.optString("art"),
            kind = runCatching { NodeKind.valueOf(j.optString("kind")) }.getOrDefault(NodeKind.FOLDER),
            progress = if (j.isNull("progress")) null else j.optDouble("progress"),
            durationSeconds = if (j.isNull("duration")) null else j.optDouble("duration"),
        )
    }
}

/// One page of [all], counting pages from zero. A page past the end is empty; a huge [pageSize] is safe.
fun <T> pageOf(all: List<T>, page: Int, pageSize: Int): List<T> {
    val from = (page.toLong() * pageSize).coerceIn(0, all.size.toLong()).toInt()
    val to = (from.toLong() + pageSize).coerceIn(0, all.size.toLong()).toInt()
    return all.subList(from, to)
}

/// The words the tree shows. The service fills them from string resources, a test uses fixed English.
interface BrowseLabels {
    val root: String
    val tabContinue: String
    val tabRecent: String
    val tabLibraries: String
    val tabDownloads: String
    val authors: String
    val series: String
    val collections: String
    val discovery: String
    val signIn: String
    val unreachable: String
    val unreachableHint: String
    val noSignal: String
    val tippaniUnreachable: String
    val absUnreachable: String
    val offlineHint: String
    val nothingDownloaded: String

    /// The one row a folder shows while the server is still answering (ADR-0084).
    val loading: String get() = "..."
    fun books(count: Int): String
    fun items(count: Int): String
}

/// The Android Auto settings of the official app, with its defaults. Dart can set them later through the
/// native store; until then these defaults apply.
data class BrowseSettings(
    /// A list longer than this is grouped by first letter.
    val drawdownLimit: Int = 100,
    /// Series books in sequence order, ascending unless this is false.
    val seriesAscending: Boolean = true,
) {
    companion object {
        const val KEY_DRAWDOWN = "auto.drawdownLimit"
        const val KEY_SERIES_ASCENDING = "auto.seriesAscending"

        fun from(kv: KeyValue): BrowseSettings {
            val d = BrowseSettings()
            return BrowseSettings(
                drawdownLimit = kv.get(KEY_DRAWDOWN)?.toIntOrNull()?.coerceAtLeast(1) ?: d.drawdownLimit,
                seriesAscending = kv.get(KEY_SERIES_ASCENDING)?.let { it != "false" } ?: d.seriesAscending,
            )
        }
    }
}

/// A book the phone holds offline, as the Downloads tab shows it. [id] is the library item id, the same id
/// the other tabs use, so tapping one plays through the same path.
data class BrowseBook(
    val id: String,
    val title: String,
    val author: String,
    val coverUrl: String? = null,
    val progress: Double? = null,
    val durationSeconds: Double? = null,
)

/// Where the Downloads tab gets its books. The download manager implements this and registers itself in
/// [DownloadedBooks.source]; until then the tab is empty.
interface DownloadedBooksSource {
    fun books(): List<BrowseBook>
}

object NoDownloads : DownloadedBooksSource {
    override fun books(): List<BrowseBook> = emptyList()
}

object DownloadedBooks {
    @Volatile
    var source: DownloadedBooksSource = NoDownloads
}

/// The ids of the tree. A book is the bare library item id (it never contains a colon or a hash); every
/// folder id has colons. A chapter of the playing book is "itemId#index" and is not ours.
object BrowseIds {
    const val ROOT = "root"
    const val RECENT_ROOT = "recent_root"
    const val CONTINUE = "tab:continue"
    const val RECENT = "tab:recent"
    const val LIBRARIES = "tab:libraries"
    const val DOWNLOADS = "tab:downloads"
    const val SIGN_IN = "info:sign_in"
    const val UNREACHABLE = "info:unreachable"
    const val NO_SIGNAL = "info:no_signal"
    const val TIPPANI_UNREACHABLE = "info:tippani_unreachable"
    const val ABS_UNREACHABLE = "info:abs_unreachable"
    const val NOTHING_DOWNLOADED = "info:nothing_downloaded"
    const val LOADING = "info:loading"

    const val LETTER = ":letter:"

    fun library(id: String) = "lib:$id"
    fun list(lib: String, kind: String) = "list:$lib:$kind"
    fun author(lib: String, id: String) = "author:$lib:$id"
    fun series(lib: String, id: String) = "series:$lib:$id"
    fun collection(lib: String, id: String) = "coll:$lib:$id"

    /// The library item id when [mediaId] names a book, else null.
    fun bookId(mediaId: String): String? {
        val id = mediaId.removePrefix(ListenService.BOOK_PREFIX)
        return if (id.isEmpty() || id.contains(':') || id.contains('#')) null else id
    }
}
