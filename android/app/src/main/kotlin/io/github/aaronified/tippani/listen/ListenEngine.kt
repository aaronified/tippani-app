package io.github.aaronified.tippani.listen

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.github.aaronified.tippani.listen.clips.BookmarkRow
import io.github.aaronified.tippani.listen.clips.ClipGraph
import io.github.aaronified.tippani.listen.clips.ClipRecorder
import io.github.aaronified.tippani.listen.clips.ItemMeta
import io.github.aaronified.tippani.listen.clips.PcmTap
import io.github.aaronified.tippani.listen.clips.PlaybackFlag
import io.github.aaronified.tippani.listen.clips.TapRenderersFactory
import io.github.aaronified.tippani.listen.clips.TranscriptionHub
import io.github.aaronified.tippani.listen.clips.TranscriptionJobs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.floor

/// Plays one book and keeps ABS informed. Everything here runs on the main thread; network calls hop to
/// coroutines and come back. It has no UI and needs no Flutter engine: the service owns it.
class ListenEngine(
    private val context: Context,
    private val store: ListenStore,
    private val net: AbsNet,
) : ChapterPlayerHooks {
    private val main = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    /// Hears the audio at 1x on its way to the speaker, for bookmark clips (see clips/README.md).
    private val tap = PcmTap()
    private val recorder = ClipRecorder(tap.ring, tap.heard, ClipGraph.finisher(context)) { SystemClock.elapsedRealtime() }
    private val bookmarkRows get() = ClipGraph.store(context)

    val exo: ExoPlayer = ExoPlayer.Builder(context)
        .setRenderersFactory(TapRenderersFactory(context, tap))
        // Downloaded books are file: addresses; the default source reads those and hands http ones to OkHttp.
        .setMediaSourceFactory(DefaultMediaSourceFactory(DefaultDataSource.Factory(context, OkHttpDataSource.Factory(net.streamClient()))))
        .setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_SPEECH).build(),
            /* handleAudioFocus = */ true,
        )
        .setHandleAudioBecomingNoisy(true)
        .setWakeMode(C.WAKE_MODE_NETWORK)
        .build()

    val player = ChapterPlayer(Looper.getMainLooper(), exo, this)

    /// Called with a snapshot on every change and once a second while playing.
    var emitter: ((Map<String, Any?>) -> Unit)? = null

    /// Called when the bookmark button's state, the speed or the jump amounts changed, so the buttons are rebuilt.
    var onButtonsChanged: (() -> Unit)? = null

    private var book: PlayableBook? = null
    private var sessionId: String? = null
    private var opening = false
    private var error: String? = null
    private var syncFailed = false
    private var failures = 0
    private var syncing = false
    private var listenedMs = 0L
    private var lastTickAt = 0L
    private var lastSyncAt = 0L
    private var lastEmitAt = 0L
    private var pausedAt = 0L
    private var finished = false

    private var sleepRemainingMs: Long? = null
    private var sleepEndOfChapter = false
    private var sleepTargetSec: Double? = null

    private val bookmarkTimes = HashSet<Int>()
    private var lastBookmarked = false
    private var flushing = false

    // Offline playback: the downloaded files, and the session kept for ABS while playing them.
    private val downloads get() = DownloadGraph.manager(context)
    private val sessions get() = DownloadGraph.sessions(context)
    private var localId: String? = null

    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            main.post {
                flushBookmarks()
                flushLocalSessions()
            }
        }
    }

    init {
        ArtworkUris.factory = { id -> ArtworkProvider.uri(context.applicationContext, id) }
        exo.addListener(object : Player.Listener {
            override fun onEvents(p: Player, events: Player.Events) {
                player.refresh()
                trackPlayback()
                if (events.contains(Player.EVENT_PLAYBACK_PARAMETERS_CHANGED) || events.contains(Player.EVENT_MEDIA_ITEM_TRANSITION)) {
                    onButtonsChanged?.invoke()
                }
                emit()
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                if (isPlaying) {
                    lastTickAt = SystemClock.elapsedRealtime()
                    lastSyncAt = lastTickAt
                    main.removeCallbacks(ticker)
                    main.postDelayed(ticker, TICK_MS)
                }
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                if (!playWhenReady) {
                    pausedAt = SystemClock.elapsedRealtime()
                    exo.volume = 1f
                    remember()
                    syncNow()
                }
            }

            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_ENDED) {
                    finished = true
                    book?.let { remember(it.duration) }
                    syncNow(atEnd = true)
                    val ended = book
                    if (ended != null && ended.playMethod == "local" && store.settings.deleteAfterFinishing) {
                        main.post { finishAndDelete(ended.itemId) }
                    }
                } else if (state == Player.STATE_READY) {
                    error = null
                }
            }

            override fun onPlayerError(e: PlaybackException) {
                error = when (e.errorCode) {
                    PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
                    PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT -> "network"
                    PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS -> "server"
                    else -> "other"
                }
                emit()
            }
        })
        try {
            connectivity.registerDefaultNetworkCallback(networkCallback)
        } catch (e: Exception) {
            // Without it a pending bookmark waits for the next play instead of the network.
        }
        // Service start is an event: send the sessions an earlier run left.
        flushLocalSessions()
        ClipGraph.recorder = recorder
        // Clips a kill left waiting get their job back.
        TranscriptionJobs.schedule(context)
    }

    /// Keeps the "playing" flag the transcription gates read, finishes clips on a pause, and sets the transcription
    /// job and the playback cancel going.
    private fun trackPlayback() {
        val state = exo.playbackState
        val active = exo.playWhenReady && state != Player.STATE_IDLE && state != Player.STATE_ENDED
        recorder.poll(active)
        if (active == PlaybackFlag.active) return
        PlaybackFlag.active = active
        if (active) TranscriptionHub.playbackStarted(context) else TranscriptionJobs.schedule(context)
    }

    fun release() {
        recorder.finishAll()
        if (ClipGraph.recorder === recorder) ClipGraph.recorder = null
        PlaybackFlag.active = false
        main.removeCallbacksAndMessages(null)
        try {
            connectivity.unregisterNetworkCallback(networkCallback)
        } catch (e: Exception) {
        }
        remember()
        // A local session ends with the service, so the next run can send it.
        localId?.let { id ->
            book?.let { sessions.update(id, it.position(exo), listenedMs / 1000.0) }
            sessions.end(id)
            localId = null
        }
        scope.cancel()
        player.release()
        exo.release()
    }

    // ---- the channel's methods

    fun loaded(): PlayableBook? = book

    fun play(itemId: String, title: String, author: String, coverUrl: String?, start: Double?, paused: Boolean = false, done: (String?) -> Unit) {
        store.closed = false
        val current = book
        if (current != null && current.itemId == itemId) {
            if (paused) {
                done(null)
                return
            }
            if (sessionId == null) reopenSession()
            player.play()
            flushBookmarks()
            done(null)
            return
        }
        if (opening) {
            done("other")
            return
        }
        // A different book was playing: finish it properly first.
        closeCurrent()
        // The next play is an event: send finished local sessions.
        flushLocalSessions()
        val local = downloads.localBook(itemId)
        if (local != null) {
            // Complete on disk: play the files, open no server session, keep progress here.
            val tracks = local.tracks.map {
                AbsTrackInfo(it.index, android.net.Uri.fromFile(downloads.file(itemId, it)).toString(), it.mimeType, it.offset, it.duration)
            }
            val b = PlayableBook(itemId, title.ifEmpty { local.title }, author.ifEmpty { local.author }, coverUrl, local.duration, local.chapters, tracks, "local")
            val stored = store.lastBook?.takeIf { it.itemId == itemId }?.position
            val from = SyncRules.startPosition(start ?: stored ?: 0.0, local.duration)
            try {
                attach(b, null, from)
            } catch (e: AbsError) {
                done(e.failure.code)
                return
            }
            error = null
            store.lastBook = LastBook(itemId, b.title, b.author, coverUrl, from, local.duration, local.chapters, tracks, "local")
            if (paused) exo.pause() else player.play()
            flushBookmarks()
            done(null)
            return
        }
        opening = true
        scope.launch {
            try {
                val p = net.openPlaySession(itemId, store.deviceId())
                ClipGraph.meta(context).put(itemId, ItemMeta(p.isbn, p.asin, p.language))
                val b = PlayableBook(itemId, title, author, coverUrl, p.duration, p.chapters, p.tracks, p.playMethod)
                val from = SyncRules.startPosition(start ?: p.startTime, p.duration)
                attach(b, p.sessionId, from)
                error = null
                store.lastBook = LastBook(itemId, title, author, coverUrl, from, p.duration, p.chapters, p.tracks, p.playMethod)
                keepForContinuing(itemId)
                player.play()
                flushBookmarks()
                loadBookmarks(itemId)
                done(null)
            } catch (e: AbsError) {
                error = e.failure.code
                emit()
                done(e.failure.code)
            } finally {
                opening = false
            }
        }
    }

    /// Saves the poster and details of the book being continued, off the main thread; the widget redraws with it.
    /// A downloaded book already has both on disk.
    private fun keepForContinuing(itemId: String) {
        if (downloads.localBook(itemId) != null) return
        scope.launch {
            val kept = try {
                withContext(Dispatchers.IO) { ContinueCache.refresh(context, itemId) }
                true
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Exception) {
                false
            }
            if (kept) {
                emit()
                io.github.aaronified.tippani.listen.widget.WidgetUpdater.refresh(context)
            }
        }
    }

    fun pause() = player.pause()

    fun resume() = player.play()

    /// Stops: a last sync, the session closed. The book stays loaded and paused so it can be resumed.
    fun stop() {
        exo.pause()
        closeCurrent(keepBook = true)
        exo.stop()
        emit()
    }

    /// Closes the player (ADR-0081): the last sync and the session closed as for [stop], and then the book is unloaded, so the
    /// mini player, the lock screen controls and Android Auto's player end. The last book and its position stay for the
    /// "Continue listening" tile; [ListenStore.closed] keeps it from being brought back by itself.
    fun close() {
        exo.pause()
        closeCurrent(keepBook = false)
        store.closed = true
        io.github.aaronified.tippani.listen.widget.WidgetUpdater.refresh(context)
    }

    fun seek(seconds: Double) {
        val b = book ?: return
        b.seek(exo, seconds)
    }

    fun jump(deltaSeconds: Double) {
        val b = book ?: return
        b.seek(exo, ChapterMath.clamp(b.position(exo) + deltaSeconds, 0.0, b.duration))
    }

    fun jumpBack() = jump(-store.settings.jumpBackSeconds.toDouble())

    fun jumpForward() = jump(store.settings.jumpForwardSeconds.toDouble())

    fun skipChapter(direction: Int) {
        val b = book ?: return
        if (b.chapterless) return
        ChapterMath.skipTarget(b.chapters, b.position(exo), direction)?.let { b.seek(exo, it) }
    }

    fun setSpeed(speed: Double) {
        player.setPlaybackSpeed(SpeedSteps.clamp(speed).toFloat())
    }

    fun cycleSpeed() {
        setSpeed(SpeedSteps.next(exo.playbackParameters.speed.toDouble()))
    }

    /// The speed the player is at now, for the speed button's picture.
    fun speedNow(): Double = exo.playbackParameters.speed.toDouble()

    fun setSleepTimer(minutes: Int?, endOfChapter: Boolean) {
        val b = book
        if (endOfChapter && b != null && !b.chapterless) {
            sleepEndOfChapter = true
            sleepRemainingMs = null
            sleepTargetSec = SleepMath.endOfChapterTarget(b.chapters, b.position(exo))
        } else if (minutes != null && minutes > 0) {
            sleepEndOfChapter = false
            sleepTargetSec = null
            sleepRemainingMs = minutes * 60_000L
        }
        emit()
    }

    fun adjustSleepTimer(deltaMinutes: Int) {
        val r = sleepRemainingMs ?: return
        sleepRemainingMs = SleepMath.adjust((r / 1000).toInt(), deltaMinutes) * 1000L
        emit()
    }

    fun cancelSleepTimer() {
        sleepRemainingMs = null
        sleepEndOfChapter = false
        sleepTargetSec = null
        exo.volume = 1f
        emit()
    }

    fun setSettings(s: ListenSettings) {
        store.settings = s
        player.refresh()
        onButtonsChanged?.invoke()
        emit()
    }

    /// Writes the bookmark to the local queue first, then tries to send it. Idempotent by whole second.
    fun addBookmark(title: String?, done: (Map<String, Any?>?) -> Unit) {
        val b = book
        if (b == null) {
            done(null)
            return
        }
        val pos = b.position(exo)
        val time = floor(pos).toInt()
        val name = title?.takeIf { it.isNotBlank() } ?: SimpleDateFormat("d MMMM yyyy, HH:mm", Locale.ENGLISH).format(Date())
        val created = System.currentTimeMillis()
        // The row first, before the ABS bookmark and before any audio: a kill after this line loses nothing.
        val chapter = if (b.chapterless) "" else b.chapters[ChapterMath.indexAt(b.chapters, pos)].title
        val (row, isNew) = bookmarkRows.press(b.itemId, b.title, b.author, ClipGraph.meta(context).get(b.itemId), pos, chapter, created)
        store.bookmarks.add(PendingBookmark(b.itemId, time, name, created))
        if (isNew) startClip(row, pos)
        bookmarkTimes.add(time)
        emit()
        flushBookmarks()
        done(mapOf("time" to time, "title" to name, "createdAt" to created))
    }

    fun toggleBookmark() = addBookmark(null) {}

    /// Starts the clip for a new row from the tap; with nothing in the ring (just after a seek, or a start), the
    /// downloaded file is sliced instead when the book is on the phone. A streamed book with an empty ring keeps
    /// its row pending.
    private fun startClip(row: BookmarkRow, pos: Double) {
        val s = store.settings
        val started = recorder.begin(
            row.uuid, s.bookmarkWindowBeforeSeconds, s.bookmarkWindowAfterSeconds, pos, exo.isPlaying, exo.playbackParameters.speed,
        )
        if (!started && downloads.isDownloaded(row.itemId)) ClipGraph.finisher(context).sliceAndSaveAsync(row)
    }

    private fun flusher() = ClipGraph.flusher(context)

    fun snapshot(): Map<String, Any?>? {
        val b = book ?: return null
        val pos = b.position(exo)
        return mapOf(
            "itemId" to b.itemId,
            "title" to b.title,
            "author" to b.author,
            "coverUrl" to (Posters.uri(context, b.itemId) ?: b.coverUrl),
            "playing" to exo.isPlaying,
            "buffering" to (exo.playbackState == Player.STATE_BUFFERING && exo.playWhenReady),
            "positionSeconds" to pos,
            "durationSeconds" to b.duration,
            "chapterIndex" to if (b.chapterless) -1 else ChapterMath.indexAt(b.chapters, pos),
            "chapters" to if (b.chapterless) emptyList<Map<String, Any?>>() else b.chapters.map {
                mapOf("title" to it.title, "start" to it.start, "end" to it.end)
            },
            "speed" to exo.playbackParameters.speed.toDouble(),
            "sleepRemainingSeconds" to sleepRemainingSeconds(b, pos),
            "sleepEndOfChapter" to sleepEndOfChapter,
            "syncFailed" to syncFailed,
            "playMethod" to b.playMethod,
            "error" to error,
            "bookmarkedNow" to isBookmarked(pos),
            "downloaded" to downloads.isDownloaded(b.itemId),
        )
    }

    /// Stops [itemId] and lets go of its files, so they can be deleted. Nothing happens if it is not loaded.
    fun unload(itemId: String) {
        if (book?.itemId != itemId) return
        exo.pause()
        closeCurrent()
        emit()
    }

    private fun finishAndDelete(itemId: String) {
        if (book?.itemId != itemId) return
        unload(itemId)
        val lb = store.lastBook
        if (lb != null && lb.itemId == itemId && lb.playMethod == "local") store.lastBook = null
        downloads.delete(itemId)
    }

    /// Sends the local sessions that have ended. Never blocks the main thread; failures leave them queued.
    private fun flushLocalSessions() {
        scope.launch {
            try {
                DownloadGraph.uploadSessions(context)
            } catch (e: Exception) {
            }
        }
    }

    fun isBookmarkedNow(): Boolean = book?.let { isBookmarked(it.position(exo)) } ?: false

    // lit for the whole of a bookmark, not only the second it was pressed in
    private fun isBookmarked(pos: Double): Boolean {
        if (bookmarkTimes.contains(floor(pos).toInt())) return true
        val item = book?.itemId ?: return false
        val before = store.settings.bookmarkWindowBeforeSeconds
        val after = store.settings.bookmarkWindowAfterSeconds
        return bookmarkRows.all().any { it.itemId == item && it.covers(pos, before, after) }
    }

    private fun sleepRemainingSeconds(b: PlayableBook, pos: Double): Int? {
        sleepRemainingMs?.let { return ((it + 999) / 1000).toInt() }
        if (sleepEndOfChapter) {
            val t = sleepTargetSec ?: return null
            return (((t - pos) / exo.playbackParameters.speed.coerceAtLeast(0.1f)).coerceAtLeast(0.0)).toInt()
        }
        return null
    }

    fun emit() {
        val s = snapshot() ?: return
        lastEmitAt = SystemClock.elapsedRealtime()
        val marked = s["bookmarkedNow"] as Boolean
        if (marked != lastBookmarked) {
            lastBookmarked = marked
            onButtonsChanged?.invoke()
        }
        emitter?.invoke(s)
    }

    // ---- loading

    private fun trackItem(serverUrl: String, t: AbsTrackInfo, itemId: String): MediaItem {
        val url = if (t.contentUrl.startsWith("http") || t.contentUrl.startsWith("file:")) t.contentUrl else serverUrl + t.contentUrl
        val b = MediaItem.Builder().setUri(url).setMediaId("$itemId/${t.index}")
        if (url.contains(".m3u8")) b.setMimeType(MimeTypes.APPLICATION_M3U8) else if (t.mimeType.isNotEmpty()) b.setMimeType(t.mimeType)
        return b.build()
    }

    private fun attach(b: PlayableBook, session: String?, startSeconds: Double) {
        // A downloaded book needs no server, so no sign-in either.
        val server = net.serverUrl() ?: if (b.playMethod == "local") "" else throw AbsError(AbsFailure.UNAUTHORISED)
        book = b
        sessionId = session
        localId = if (b.playMethod == "local") sessions.begin(b.itemId, b.title, b.author, startSeconds, b.duration) else null
        finished = false
        syncFailed = false
        failures = 0
        listenedMs = 0
        pausedAt = 0
        bookmarkTimes.clear()
        store.bookmarks.all().filter { it.itemId == b.itemId }.forEach { bookmarkTimes.add(it.time) }
        player.setBook(b)
        exo.setMediaItems(b.tracks.map { trackItem(server, it, b.itemId) }, false)
        exo.prepare()
        b.seek(exo, startSeconds)
        exo.volume = 1f
        emit()
    }

    /// Best effort: the bookmarks already on the server, so the button shows which seconds have one.
    private fun loadBookmarks(itemId: String) {
        scope.launch {
            try {
                net.bookmarks(itemId).forEach { bookmarkTimes.add(it.time) }
                emit()
            } catch (e: AbsError) {
            }
        }
    }

    private fun reopenSession() {
        val b = book ?: return
        if (b.playMethod == "local") {
            // No server session for a downloaded book; a new local one after a stop.
            if (localId == null) localId = sessions.begin(b.itemId, b.title, b.author, b.position(exo), b.duration)
            return
        }
        if (opening) return
        opening = true
        scope.launch {
            try {
                val p = net.openPlaySession(b.itemId, store.deviceId())
                if (book === b) sessionId = p.sessionId
                error = null
            } catch (e: AbsError) {
                // Playing goes on without a session; progress is kept here and sent when one opens.
                if (e.failure == AbsFailure.UNAUTHORISED) error = e.failure.code
            } finally {
                opening = false
            }
        }
    }

    /// Restores the last book from the local store with no network, paused. Returns false when there is none.
    fun restoreLast(): Boolean {
        val lb = store.lastBook ?: return false
        if (book?.itemId == lb.itemId) return true
        val local = lb.playMethod == "local"
        // A downloaded book needs its files, not the server.
        if (local && downloads.localBook(lb.itemId) == null) return false
        if (!local && net.serverUrl() == null) return false
        val b = PlayableBook(lb.itemId, lb.title, lb.author, lb.coverUrl, lb.duration, lb.chapters, lb.tracks, lb.playMethod)
        return try {
            attach(b, null, SyncRules.startPosition(lb.position, lb.duration))
            exo.pause()
            // a book brought back on purpose (the Continue tile, a tapped book) ends the closed state
            store.closed = false
            if (!local) keepForContinuing(lb.itemId)
            true
        } catch (e: AbsError) {
            false
        }
    }

    // ---- hooks from ChapterPlayer

    override fun beforePlay() {
        val b = book ?: return
        if (exo.playbackState == Player.STATE_IDLE) exo.prepare()
        if (finished && exo.playbackState == Player.STATE_ENDED) {
            b.seek(exo, 0.0)
            finished = false
        }
        if (pausedAt > 0 && !store.settings.disableAutoRewind) {
            val pos = b.position(exo)
            val chapter = b.chapters[ChapterMath.indexAt(b.chapters, pos)]
            val target = AutoRewind.resumeFrom(pos, SystemClock.elapsedRealtime() - pausedAt, chapter.start)
            if (target < pos) b.seek(exo, target)
        }
        pausedAt = 0
        exo.volume = 1f
        if (sessionId == null) reopenSession()
        flushBookmarks()
    }

    override fun onStop() {
        closeCurrent(keepBook = true)
        exo.stop()
    }

    override fun onSetItems(startIndex: Int, startPositionMs: Long) {
        if (!restoreLast()) return
        val b = book ?: return
        // No position given: keep the stored one.
        if (startPositionMs == C.TIME_UNSET || startPositionMs < 0) return
        val i = startIndex.coerceIn(0, b.chapters.size - 1)
        val off = startPositionMs / 1000.0
        b.seek(exo, ChapterMath.toBook(b.chapters[i], off))
    }

    override fun canRestore(): Boolean = book == null && store.lastBook != null && !store.closed

    override fun settings(): ListenSettings = store.settings

    /// The chapters of the last book as items, with the index and position (chapter-relative, ms) to start
    /// at. For `onPlaybackResumption` and the browse tree: local data only.
    fun resumptionItems(): Triple<List<MediaItem>, Int, Long>? {
        if (store.closed) return null
        val lb = store.lastBook ?: return null
        val b = PlayableBook(lb.itemId, lb.title, lb.author, lb.coverUrl, lb.duration, lb.chapters, lb.tracks, lb.playMethod)
        val i = ChapterMath.indexAt(b.chapters, lb.position)
        val rel = ((lb.position - b.chapters[i].start).coerceAtLeast(0.0) * 1000).toLong()
        return Triple(b.chapters.indices.map { b.chapterItem(it) }, i, rel)
    }

    // ---- progress

    private fun remember(position: Double? = null) {
        val b = book ?: return
        val lb = store.lastBook ?: return
        if (lb.itemId != b.itemId) return
        store.lastBook = lb.copy(position = position ?: b.position(exo))
    }

    private fun closeCurrent(keepBook: Boolean = false) {
        val b = book ?: return
        // Stopping or switching books ends any clip still being captured, with what it has.
        recorder.finishAll()
        val id = sessionId
        val pos = b.position(exo)
        val listened = listenedMs / 1000.0
        listenedMs = 0
        remember(pos)
        sessionId = null
        localId?.let {
            sessions.update(it, pos, listened)
            sessions.end(it)
            localId = null
            flushLocalSessions()
        }
        if (id != null) {
            scope.launch {
                try {
                    net.close(id, pos, listened)
                } catch (e: AbsError) {
                    if (e.failure == AbsFailure.UNAUTHORISED) error = e.failure.code
                }
            }
        }
        if (!keepBook) {
            book = null
            player.setBook(null)
            exo.stop()
            exo.clearMediaItems()
        }
    }

    private fun metered() = try {
        connectivity.isActiveNetworkMetered
    } catch (e: Exception) {
        false
    }

    fun syncNow(atEnd: Boolean = false) {
        val b = book ?: return
        if (b.playMethod == "local") {
            // A write to the phone's own store, no request.
            val lid = localId ?: return
            val at = if (atEnd) b.duration else b.position(exo)
            val heard = listenedMs / 1000.0
            listenedMs = 0
            lastSyncAt = SystemClock.elapsedRealtime()
            remember(at)
            sessions.update(lid, at, heard)
            return
        }
        val id = sessionId ?: return
        if (syncing) return
        syncing = true
        val pos = if (atEnd) b.duration else b.position(exo)
        val listened = listenedMs / 1000.0
        listenedMs = 0
        lastSyncAt = SystemClock.elapsedRealtime()
        remember(pos)
        scope.launch {
            try {
                net.sync(id, pos, listened, b.duration)
                failures = 0
                syncFailed = false
                if (error == "unauthorised" || error == "network") error = null
            } catch (e: AbsError) {
                listenedMs += (listened * 1000).toLong()
                failures++
                if (failures >= SyncRules.FAILURES_BEFORE_ERROR) syncFailed = true
                if (e.failure == AbsFailure.UNAUTHORISED) error = e.failure.code
            } finally {
                syncing = false
                emit()
            }
        }
    }

    fun flushBookmarks() {
        if (flushing) return
        val pending = store.bookmarks.all()
        if (pending.isEmpty()) return
        flushing = true
        scope.launch {
            try {
                // Offline or failing: what is left stays queued for the next play, resume or network event. A sent
                // bookmark also marks its row as synced.
                flusher().flush()
            } finally {
                flushing = false
            }
        }
    }

    // ---- the clock

    private val ticker = object : Runnable {
        override fun run() {
            val now = SystemClock.elapsedRealtime()
            val dt = now - lastTickAt
            lastTickAt = now
            val b = book
            if (b != null && exo.isPlaying) {
                listenedMs += dt
                recorder.poll(true)
                tickSleep(b, dt)
                if (now - lastSyncAt >= SyncRules.intervalMs(metered())) syncNow()
                if (now - lastEmitAt >= 1000) emit()
            }
            if (exo.isPlaying) main.postDelayed(this, TICK_MS)
        }
    }

    private fun tickSleep(b: PlayableBook, dt: Long) {
        val fadeOff = store.settings.disableFade
        sleepRemainingMs?.let { r ->
            val left = r - dt
            if (left <= 0) {
                expireSleep()
            } else {
                sleepRemainingMs = left
                exo.volume = SleepMath.volume(left / 1000.0, fadeOff)
            }
            return
        }
        if (sleepEndOfChapter) {
            val t = sleepTargetSec ?: return
            val remaining = (t - b.position(exo)) / exo.playbackParameters.speed.coerceAtLeast(0.1f)
            if (remaining <= TICK_MS / 1000.0) {
                expireSleep()
            } else {
                exo.volume = SleepMath.volume(remaining, fadeOff)
            }
        }
    }

    private fun expireSleep() {
        sleepRemainingMs = null
        sleepEndOfChapter = false
        sleepTargetSec = null
        exo.pause()
        exo.volume = 1f
    }

    private companion object {
        const val TICK_MS = 500L
    }
}
