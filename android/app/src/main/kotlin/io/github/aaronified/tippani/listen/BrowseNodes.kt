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
    val tabDownloads: String
    val tabLibrary: String
    val signIn: String
    val unreachable: String
    val unreachableHint: String
    val noSignal: String
    val tippaniUnreachable: String
    val absUnreachable: String

    /// The one row the Library shows while the server is still answering (ADR-0084).
    val connecting: String get() = "..."

    /// The row holding books [from] to [to] of a Library too long for one answer.
    fun booksRange(from: Int, to: Int): String
}

/// A book the phone holds offline, as the Downloads tab shows it. [id] is the library item id, the same id
/// the Library uses, so tapping one plays through the same path.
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
    const val DOWNLOADS = "tab:downloads"
    const val LIBRARY = "tab:library"
    const val SIGN_IN = "info:sign_in"
    const val UNREACHABLE = "info:unreachable"
    const val NO_SIGNAL = "info:no_signal"
    const val TIPPANI_UNREACHABLE = "info:tippani_unreachable"
    const val ABS_UNREACHABLE = "info:abs_unreachable"
    const val LOADING = "info:loading"

    private const val PART_PREFIX = "library:part:"

    /// The row holding the [part]th run of a long Library, counting from zero.
    fun libraryPartId(part: Int) = "$PART_PREFIX$part"

    /// The run [mediaId] holds, when it is such a row, else null.
    fun libraryPart(mediaId: String): Int? =
        if (mediaId.startsWith(PART_PREFIX)) mediaId.removePrefix(PART_PREFIX).toIntOrNull()?.takeIf { it > 0 } else null

    /// The library item id when [mediaId] names a book, else null.
    fun bookId(mediaId: String): String? {
        val id = mediaId.removePrefix(ListenService.BOOK_PREFIX)
        return if (id.isEmpty() || id.contains(':') || id.contains('#')) null else id
    }
}
