package io.github.aaronified.tippani.listen

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Bundle
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.session.LibraryResult
import androidx.media3.session.MediaLibraryService
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaConstants
import com.google.common.collect.ImmutableList
import com.google.common.util.concurrent.ListenableFuture
import com.google.common.util.concurrent.MoreExecutors
import com.google.common.util.concurrent.SettableFuture
import io.github.aaronified.tippani.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.resume

/// The words of the tree, from string resources (English and Bengali).
class ResourceLabels(private val context: Context) : BrowseLabels {
    override val root get() = context.getString(R.string.listen_root)
    override val tabDownloads get() = context.getString(R.string.listen_tab_downloads)
    override val tabLibrary get() = context.getString(R.string.listen_tab_library)
    override val signIn get() = context.getString(R.string.listen_sign_in_on_phone)
    override val unreachable get() = context.getString(R.string.listen_unreachable)
    override val unreachableHint get() = context.getString(R.string.listen_unreachable_hint)
    override val noSignal get() = context.getString(R.string.listen_no_signal)
    override val tippaniUnreachable get() = context.getString(R.string.listen_tippani_unreachable)
    override val absUnreachable get() = context.getString(R.string.listen_abs_unreachable)
    override val connecting get() = context.getString(R.string.listen_connecting)
    override fun booksRange(from: Int, to: Int): String = context.getString(R.string.listen_books_range, from, to)
}

/// Turns a [Node] into the `MediaItem` the car shows.
object BrowseMedia {
    /// A book's row carries the address this app serves its poster at ([authority], [ArtworkProvider]), not the node's
    /// own: a car can open neither a file in this app's folder nor a web address it cannot sign in to.
    fun toMediaItem(n: Node, authority: String): MediaItem {
        val meta = MediaMetadata.Builder().setTitle(n.title)
        n.subtitle?.let { meta.setSubtitle(it) }
        when (n.kind) {
            NodeKind.FOLDER -> meta.setIsBrowsable(true).setIsPlayable(false).setMediaType(MediaMetadata.MEDIA_TYPE_FOLDER_AUDIO_BOOKS)
            NodeKind.INFO -> meta.setIsBrowsable(false).setIsPlayable(false)
            NodeKind.BOOK -> {
                ListedBooks.shared.address(authority, n.id)?.let { meta.setArtworkUri(Uri.parse(it)) }
                meta.setIsBrowsable(false).setIsPlayable(true).setMediaType(MediaMetadata.MEDIA_TYPE_AUDIO_BOOK)
                n.subtitle?.let { meta.setArtist(it) }
                n.durationSeconds?.let { meta.setDurationMs((it * 1000).toLong()) }
                // The played bar Android Auto draws under a row.
                val p = n.progress
                if (p != null && p > 0) {
                    val extras = Bundle()
                    extras.putInt(
                        MediaConstants.EXTRAS_KEY_COMPLETION_STATUS,
                        if (p >= 0.999) MediaConstants.EXTRAS_VALUE_COMPLETION_STATUS_FULLY_PLAYED
                        else MediaConstants.EXTRAS_VALUE_COMPLETION_STATUS_PARTIALLY_PLAYED,
                    )
                    extras.putDouble(MediaConstants.EXTRAS_KEY_COMPLETION_PERCENTAGE, p.coerceIn(0.0, 1.0))
                    meta.setExtras(extras)
                }
            }
        }
        return MediaItem.Builder().setMediaId(n.id).setMediaMetadata(meta.build()).build()
    }
}

/// The service's side of browsing: answers Media3's library callbacks from a [BrowseTree] and turns a tapped
/// or spoken book into a play through [ListenEngine]. Network work runs on the IO dispatcher; only the engine
/// call is on the main thread.
///
/// Media3 binds a `MediaLibraryService` for a browser (the car) without starting it as a foreground service;
/// the service goes foreground by itself when audio starts. Nothing here changes that, and nothing here
/// plays on connect: a book starts only when a controller sets it.
class BrowseHost(context: Context, private val engine: ListenEngine, private val store: ListenStore) {
    private val app = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val labels = ResourceLabels(app)
    private val net = ListenGraph.net(app)
    private val connectivity = app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    /// The Library rows a car has asked for, to tell it about when the network changes.
    private val asked: MutableSet<String> = ConcurrentHashMap.newKeySet<String>().apply { add(BrowseIds.LIBRARY) }

    val tree = BrowseTree(
        net = net,
        account = { store.account },
        labels = labels,
        cache = BrowseCache(File(app.filesDir, "browse")),
        lastBook = { store.lastBook?.let { lastNode(it) } },
        online = {
            val cm = connectivity
            try {
                cm.getNetworkCapabilities(cm.activeNetwork)?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
            } catch (e: Exception) {
                true
            }
        },
    )

    /// The service's session, for telling the car that a folder it was shown has changed. Set once, after the session is built.
    @Volatile
    private var session: MediaLibraryService.MediaLibrarySession? = null

    fun attach(s: MediaLibraryService.MediaLibrarySession) {
        session = s
    }

    /// Folders get a few seconds to answer; a slow server is waited for in the background and the car is told (ADR-0084). The
    /// scope is its own, on the IO dispatcher, and is not cancelled when a car request goes away.
    private val background = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val budget = BrowseBudget(
        scope = background,
        full = { tree.children(it) },
        quick = { tree.quick(it) },
        local = { tree.needsNoNetwork(it) },
        placeholder = { listOf(Node(BrowseIds.LOADING, labels.connecting, kind = NodeKind.INFO)) },
        changed = { parent, nodes ->
            // Media3 wants the session's own thread for this.
            scope.launch { session?.notifyChildrenChanged(parent, nodes.size, null) }
        },
    )

    /// An event, not a poll: the system says the default network came or went, and the Library is tried again.
    private val networkWatch = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = networkChanged()
        override fun onLost(network: Network) = networkChanged()
    }

    init {
        try {
            connectivity.registerDefaultNetworkCallback(networkWatch)
        } catch (e: Exception) {
            // Without it the list is tried again the next time it is opened.
        }
    }

    private fun networkChanged() {
        net.networkChanged()
        budget.restart()
        // Telling the car makes it ask again, which is the new attempt.
        scope.launch { for (id in asked) session?.notifyChildrenChanged(id, 1, null) }
    }

    fun release() {
        try {
            connectivity.unregisterNetworkCallback(networkWatch)
        } catch (e: Exception) {
            // It was never registered.
        }
        scope.cancel()
        background.cancel()
    }

    private fun lastNode(lb: LastBook) = Node(
        lb.itemId, lb.title, lb.author.ifEmpty { null }, lb.coverUrl, NodeKind.BOOK,
        if (lb.duration > 0 && lb.position > 0) (lb.position / lb.duration).coerceIn(0.0, 1.0) else null,
        lb.duration.takeIf { it > 0 },
    )

    private fun <T> future(block: suspend () -> T): ListenableFuture<T> {
        val f = SettableFuture.create<T>()
        val job = scope.launch {
            try {
                f.set(block())
            } catch (e: CancellationException) {
                f.cancel(false)
                throw e
            } catch (e: Throwable) {
                f.setException(e)
            }
        }
        f.addListener({ if (f.isCancelled) job.cancel() }, MoreExecutors.directExecutor())
        return f
    }

    private suspend fun <T> io(block: suspend () -> T): T = withContext(Dispatchers.IO) { block() }

    private fun shown(n: Node): MediaItem = BrowseMedia.toMediaItem(n, ArtworkProvider.authority(app))

    private fun page(all: List<Node>, page: Int, pageSize: Int): ImmutableList<MediaItem> =
        ImmutableList.copyOf(pageOf(all, page, pageSize).map { shown(it) })

    // ---- browsing

    fun root(params: MediaLibraryService.LibraryParams?): ListenableFuture<LibraryResult<MediaItem>> {
        // A "recent" root is what the car asks for to offer resuming: it lists the last book from local data.
        val id = if (params?.isRecent == true) BrowseIds.RECENT_ROOT else BrowseIds.ROOT
        return future { LibraryResult.ofItem(shown(Node(id, labels.root)), params) }
    }

    fun item(mediaId: String): ListenableFuture<LibraryResult<MediaItem>> = future {
        val n = io { tree.item(mediaId) }
        if (n != null) LibraryResult.ofItem(shown(n), null) else LibraryResult.ofError(LibraryResult.RESULT_ERROR_BAD_VALUE)
    }

    fun children(
        parentId: String,
        page: Int,
        pageSize: Int,
        params: MediaLibraryService.LibraryParams?,
    ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> = future {
        if (tree.isLibrary(parentId)) asked.add(parentId)
        LibraryResult.ofItemList(page(budget.children(parentId), page, pageSize), params)
    }

    fun search(
        session: MediaLibraryService.MediaLibrarySession,
        browser: MediaSession.ControllerInfo,
        query: String,
        params: MediaLibraryService.LibraryParams?,
    ): ListenableFuture<LibraryResult<Void>> = future {
        val n = io { tree.search(query) }.size
        session.notifySearchResultChanged(browser, query, n, params)
        LibraryResult.ofVoid()
    }

    fun searchResult(
        query: String,
        page: Int,
        pageSize: Int,
        params: MediaLibraryService.LibraryParams?,
    ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> = future {
        LibraryResult.ofItemList(page(io { tree.search(query) }, page, pageSize), params)
    }

    // ---- playing

    /// Whether [items] ask for one of our books: a tapped row (a library item id) or a voice request (a search
    /// query and no id). Anything else, such as the chapters of the playing book, is not ours.
    fun isOurs(items: List<MediaItem>): Boolean {
        val first = items.firstOrNull() ?: return false
        return BrowseIds.bookId(first.mediaId) != null || first.requestMetadata.searchQuery != null
    }

    /// Starts the book [items] name, at the server's position, and answers with its chapters for the session.
    /// With no network the last book can still resume from local data.
    fun resolve(items: List<MediaItem>): ListenableFuture<MediaSession.MediaItemsWithStartPosition> = future {
        val first = items.first()
        val direct = BrowseIds.bookId(first.mediaId)
        val node = if (direct != null) {
            io { tree.item(direct) } ?: store.lastBook?.takeIf { it.itemId == direct }?.let { lastNode(it) } ?: Node(direct, direct, kind = NodeKind.BOOK)
        } else {
            io { tree.bestMatch(first.requestMetadata.searchQuery.orEmpty()) } ?: throw UnsupportedOperationException("no match")
        }
        val err = suspendCancellableCoroutine<String?> { c ->
            engine.play(node.id, node.title, node.subtitle.orEmpty(), node.artworkUrl, null) { c.resume(it) }
        }
        if (err != null) {
            val last = store.lastBook
            val local = err == AbsFailure.NETWORK.code && last != null && last.itemId == node.id && engine.restoreLast()
            if (!local) throw UnsupportedOperationException(err)
        }
        val r = engine.resumptionItems() ?: throw UnsupportedOperationException("not available")
        MediaSession.MediaItemsWithStartPosition(r.first, r.second, r.third)
    }
}
