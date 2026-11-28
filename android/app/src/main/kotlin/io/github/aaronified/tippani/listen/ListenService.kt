package io.github.aaronified.tippani.listen

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import androidx.core.content.IntentCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.session.CommandButton
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.LibraryResult
import androidx.media3.session.MediaLibraryService
import androidx.media3.session.MediaSession
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.collect.ImmutableList
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import io.github.aaronified.tippani.R

/// Single, double and triple presses of a headset or steering-wheel button, the official app's way:
/// one toggles, two jump back and play, three or more jump forward and play.
class MediaButtonPresses(private val handler: Handler, private val onPresses: (Int) -> Unit) {
    private var count = 0
    private val fire = Runnable {
        val n = count
        count = 0
        onPresses(n)
    }

    fun press() {
        count++
        handler.removeCallbacks(fire)
        handler.postDelayed(fire, WINDOW_MS)
    }

    private companion object {
        const val WINDOW_MS = 350L
    }
}

/// The player service: ExoPlayer for the whole book behind a [ChapterPlayer], the media session Android Auto,
/// the notification and headset buttons talk to, and the [ListenEngine] that keeps ABS informed. It works with
/// no Flutter engine, which is the point of it being native.
class ListenService : MediaLibraryService() {
    private lateinit var engine: ListenEngine
    private var session: MediaLibrarySession? = null
    private lateinit var presses: MediaButtonPresses

    override fun onCreate() {
        super.onCreate()
        val store = ListenGraph.store(this)
        engine = ListenEngine(this, store, ListenGraph.net(this))
        presses = MediaButtonPresses(Handler(Looper.getMainLooper())) { n -> onPresses(n) }
        val s = MediaLibrarySession.Builder(this, engine.player, callback).build()
        session = s
        setMediaNotificationProvider(
            DefaultMediaNotificationProvider.Builder(this).setChannelName(R.string.listen_channel_name).build(),
        )
        engine.onButtonsChanged = { updateButtons() }
        updateButtons()
        engine.emitter = { ListenHub.emit(it) }
        ListenHub.attach(engine)
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaLibrarySession? = session

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiping the app away keeps a playing book going; a paused one has nothing to keep the service for.
        if (!engine.exo.playWhenReady) stopSelf()
    }

    override fun onDestroy() {
        ListenHub.detach(engine)
        session?.release()
        session = null
        engine.release()
        super.onDestroy()
    }

    private fun onPresses(n: Int) {
        if (engine.loaded() == null && !engine.restoreLast()) return
        when {
            n <= 1 -> if (engine.exo.playWhenReady) engine.pause() else engine.resume()
            n == 2 -> {
                engine.jumpBack()
                engine.resume()
            }
            else -> {
                engine.jumpForward()
                engine.resume()
            }
        }
    }

    // ---- buttons

    private fun button(command: String, icon: Int, label: String, vararg slots: Int): CommandButton {
        val b = CommandButton.Builder(icon)
            .setSessionCommand(SessionCommand(command, Bundle.EMPTY))
            .setDisplayName(label)
        if (slots.isNotEmpty()) b.setSlots(*slots)
        return b.build()
    }

    /// The custom buttons. On the phone's notification the jumps take the back and forward slots, as in the
    /// official app. Android Auto keeps Previous and Next (chapter skips) there, so its jumps go to the overflow.
    private fun buttons(forCar: Boolean): ImmutableList<CommandButton> {
        val s = ListenGraph.store(this).settings
        val back = button(
            ACTION_JUMP_BACK, CommandButton.ICON_SKIP_BACK_10,
            getString(R.string.listen_jump_back, s.jumpBackSeconds),
            *(if (forCar) intArrayOf() else intArrayOf(CommandButton.SLOT_BACK)),
        )
        val forward = button(
            ACTION_JUMP_FORWARD, CommandButton.ICON_SKIP_FORWARD_10,
            getString(R.string.listen_jump_forward, s.jumpForwardSeconds),
            *(if (forCar) intArrayOf() else intArrayOf(CommandButton.SLOT_FORWARD)),
        )
        val speed = button(ACTION_SPEED, CommandButton.ICON_PLAYBACK_SPEED, getString(R.string.listen_speed))
        val marked = engine.isBookmarkedNow()
        val bookmark = button(
            ACTION_BOOKMARK,
            if (marked) CommandButton.ICON_BOOKMARK_FILLED else CommandButton.ICON_BOOKMARK_UNFILLED,
            getString(R.string.listen_bookmark),
        )
        return ImmutableList.of(back, forward, speed, bookmark)
    }

    private fun isCar(s: MediaSession, c: MediaSession.ControllerInfo) = s.isAutomotiveController(c) || s.isAutoCompanionController(c)

    private fun updateButtons() {
        val s = session ?: return
        s.setMediaButtonPreferences(buttons(false))
        for (c in s.connectedControllers) {
            if (isCar(s, c)) s.setMediaButtonPreferences(c, buttons(true))
        }
    }

    // ---- the session's callback

    private val callback = object : MediaLibrarySession.Callback {
        override fun onConnect(session: MediaSession, controller: MediaSession.ControllerInfo): MediaSession.ConnectionResult {
            val commands = MediaSession.ConnectionResult.DEFAULT_SESSION_AND_LIBRARY_COMMANDS.buildUpon()
                .add(SessionCommand(ACTION_JUMP_BACK, Bundle.EMPTY))
                .add(SessionCommand(ACTION_JUMP_FORWARD, Bundle.EMPTY))
                .add(SessionCommand(ACTION_SPEED, Bundle.EMPTY))
                .add(SessionCommand(ACTION_BOOKMARK, Bundle.EMPTY))
                .build()
            return MediaSession.ConnectionResult.AcceptedResultBuilder(session)
                .setAvailableSessionCommands(commands)
                .setMediaButtonPreferences(buttons(isCar(session, controller)))
                .build()
        }

        override fun onCustomCommand(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
            customCommand: SessionCommand,
            args: Bundle,
        ): ListenableFuture<SessionResult> {
            when (customCommand.customAction) {
                ACTION_JUMP_BACK -> engine.jumpBack()
                ACTION_JUMP_FORWARD -> engine.jumpForward()
                ACTION_SPEED -> engine.cycleSpeed()
                ACTION_BOOKMARK -> engine.toggleBookmark()
                else -> return Futures.immediateFuture(SessionResult(SessionResult.RESULT_ERROR_NOT_SUPPORTED))
            }
            return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
        }

        override fun onMediaButtonEvent(
            session: MediaSession,
            controllerInfo: MediaSession.ControllerInfo,
            intent: Intent,
        ): Boolean {
            val ev = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_KEY_EVENT, KeyEvent::class.java) ?: return false
            val handled = when (ev.keyCode) {
                KeyEvent.KEYCODE_HEADSETHOOK, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> {
                    if (ev.action == KeyEvent.ACTION_DOWN && ev.repeatCount == 0) presses.press()
                    true
                }
                KeyEvent.KEYCODE_MEDIA_NEXT, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> {
                    if (ev.action == KeyEvent.ACTION_DOWN) engine.jumpForward()
                    true
                }
                KeyEvent.KEYCODE_MEDIA_PREVIOUS, KeyEvent.KEYCODE_MEDIA_REWIND -> {
                    if (ev.action == KeyEvent.ACTION_DOWN) engine.jumpBack()
                    true
                }
                else -> false
            }
            return handled
        }

        override fun onPlaybackResumption(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
        ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> {
            // Local data only, and no autoplay: this restores the item and position, nothing more.
            val r = engine.resumptionItems()
                ?: return Futures.immediateFailedFuture(UnsupportedOperationException("nothing to resume"))
            return Futures.immediateFuture(MediaSession.MediaItemsWithStartPosition(r.first, r.second, r.third))
        }

        override fun onSetMediaItems(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
            mediaItems: MutableList<MediaItem>,
            startIndex: Int,
            startPositionMs: Long,
        ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> {
            val first = mediaItems.firstOrNull()
            if (first != null && first.mediaId.startsWith(BOOK_PREFIX)) {
                val last = ListenGraph.store(this@ListenService).lastBook
                if (last != null && first.mediaId == BOOK_PREFIX + last.itemId && engine.restoreLast()) {
                    val r = engine.resumptionItems()
                    if (r != null) return Futures.immediateFuture(MediaSession.MediaItemsWithStartPosition(r.first, r.second, r.third))
                }
                return Futures.immediateFailedFuture(UnsupportedOperationException("not available"))
            }
            return super.onSetMediaItems(mediaSession, controller, mediaItems, startIndex, startPositionMs)
        }

        override fun onGetLibraryRoot(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            params: MediaLibraryService.LibraryParams?,
        ): ListenableFuture<LibraryResult<MediaItem>> =
            Futures.immediateFuture(LibraryResult.ofItem(folder(ROOT_ID, getString(R.string.listen_root)), params))

        override fun onGetItem(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            mediaId: String,
        ): ListenableFuture<LibraryResult<MediaItem>> {
            val item = when {
                mediaId == ROOT_ID -> folder(ROOT_ID, getString(R.string.listen_root))
                mediaId == CONTINUE_ID -> folder(CONTINUE_ID, getString(R.string.listen_continue))
                mediaId.startsWith(BOOK_PREFIX) -> lastItem()?.takeIf { it.mediaId == mediaId }
                else -> null
            }
            return Futures.immediateFuture(
                if (item != null) LibraryResult.ofItem(item, null) else LibraryResult.ofError(LibraryResult.RESULT_ERROR_BAD_VALUE),
            )
        }

        override fun onGetChildren(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            parentId: String,
            page: Int,
            pageSize: Int,
            params: MediaLibraryService.LibraryParams?,
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> {
            val children: List<MediaItem> = when (parentId) {
                ROOT_ID -> listOf(folder(CONTINUE_ID, getString(R.string.listen_continue)))
                CONTINUE_ID -> listOfNotNull(lastItem())
                else -> emptyList()
            }
            val from = (page * pageSize).coerceAtMost(children.size)
            val to = (from + pageSize).coerceAtMost(children.size)
            return Futures.immediateFuture(LibraryResult.ofItemList(ImmutableList.copyOf(children.subList(from, to)), params))
        }
    }

    private fun folder(id: String, title: String): MediaItem = MediaItem.Builder()
        .setMediaId(id)
        .setMediaMetadata(
            MediaMetadata.Builder().setTitle(title).setIsBrowsable(true).setIsPlayable(false)
                .setMediaType(MediaMetadata.MEDIA_TYPE_FOLDER_AUDIO_BOOKS).build(),
        )
        .build()

    /// The last-played book as one playable item, from local data.
    private fun lastItem(): MediaItem? {
        val lb = ListenGraph.store(this).lastBook ?: return null
        val meta = MediaMetadata.Builder().setTitle(lb.title).setArtist(lb.author).setSubtitle(lb.author)
            .setIsBrowsable(false).setIsPlayable(true).setMediaType(MediaMetadata.MEDIA_TYPE_AUDIO_BOOK)
        if (!lb.coverUrl.isNullOrEmpty()) meta.setArtworkUri(android.net.Uri.parse(lb.coverUrl))
        return MediaItem.Builder().setMediaId(BOOK_PREFIX + lb.itemId).setMediaMetadata(meta.build()).build()
    }

    companion object {
        const val ACTION_JUMP_BACK = "io.github.aaronified.tippani.listen.JUMP_BACK"
        const val ACTION_JUMP_FORWARD = "io.github.aaronified.tippani.listen.JUMP_FORWARD"
        const val ACTION_SPEED = "io.github.aaronified.tippani.listen.SPEED"
        const val ACTION_BOOKMARK = "io.github.aaronified.tippani.listen.BOOKMARK"
        const val ROOT_ID = "root"
        const val CONTINUE_ID = "continue"
        const val BOOK_PREFIX = "book:"

        /// Starts the service without making it a foreground service: it is started from the app while the app
        /// is visible, and goes foreground itself when audio starts.
        fun start(context: Context) {
            context.startService(Intent(context, ListenService::class.java))
        }
    }
}
