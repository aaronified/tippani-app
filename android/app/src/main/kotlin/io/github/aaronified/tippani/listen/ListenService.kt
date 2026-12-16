package io.github.aaronified.tippani.listen

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import androidx.core.content.IntentCompat
import androidx.media3.common.MediaItem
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
import com.google.common.util.concurrent.MoreExecutors
import io.github.aaronified.tippani.R
import io.github.aaronified.tippani.listen.widget.WidgetUpdater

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
    private lateinit var browse: BrowseHost

    override fun onCreate() {
        super.onCreate()
        val store = ListenGraph.store(this)
        engine = ListenEngine(this, store, ListenGraph.net(this))
        browse = BrowseHost(this, engine, store)
        DownloadGraph.installBrowseSource(this)
        presses = MediaButtonPresses(Handler(Looper.getMainLooper())) { n -> onPresses(n) }
        val s = MediaLibrarySession.Builder(this, engine.player, callback).build()
        session = s
        browse.attach(s)
        // The notification shows the phone's layout whatever the session carries for Android Auto (see updateButtons).
        setMediaNotificationProvider(
            PhoneLayoutNotificationProvider(
                DefaultMediaNotificationProvider.Builder(this).setChannelName(R.string.listen_channel_name).build(),
            ) { buttons(forCar = false) },
        )
        engine.onButtonsChanged = { updateButtons() }
        updateButtons()
        engine.emitter = {
            ListenHub.emit(it)
            WidgetUpdater.onSnapshot(applicationContext, it)
        }
        ListenHub.attach(engine)
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaLibrarySession? = session

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiping the app away keeps a playing book going; a paused one has nothing to keep the service for.
        if (!engine.exo.playWhenReady) stopSelf()
    }

    override fun onDestroy() {
        ListenHub.detach(engine)
        browse.release()
        session?.release()
        session = null
        engine.release()
        WidgetUpdater.refresh(applicationContext)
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

    private fun button(command: String, icon: Int, drawable: Int, label: String, vararg slots: Int): CommandButton {
        // [icon] is the meaning, which Android Auto draws in its own style; [drawable] is the Tabler picture the
        // phone's notification shows
        val b = CommandButton.Builder(icon)
            .setCustomIconResId(drawable)
            .setSessionCommand(SessionCommand(command, Bundle.EMPTY))
            .setDisplayName(label)
        if (slots.isNotEmpty()) b.setSlots(*slots)
        return b.build()
    }

    /// The picture for the speed button: the number itself ("1.25x"), so the level can be read without opening
    /// anything. Media3's own constant is the meaning for the car, the nearest of the few it has.
    private fun speedButton(speed: Double, slot: Int): CommandButton {
        val step = SpeedSteps.nearest(speed)
        val drawable = when (step) {
            0.5 -> R.drawable.ic_speed_050
            0.75 -> R.drawable.ic_speed_075
            1.25 -> R.drawable.ic_speed_125
            1.5 -> R.drawable.ic_speed_150
            1.75 -> R.drawable.ic_speed_175
            2.0 -> R.drawable.ic_speed_200
            else -> R.drawable.ic_speed_100
        }
        val meaning = when {
            speed < 0.65 -> CommandButton.ICON_PLAYBACK_SPEED_0_5
            speed < 0.9 -> CommandButton.ICON_PLAYBACK_SPEED_0_8
            speed < 1.1 -> CommandButton.ICON_PLAYBACK_SPEED_1_0
            speed < 1.35 -> CommandButton.ICON_PLAYBACK_SPEED_1_2
            speed < 1.65 -> CommandButton.ICON_PLAYBACK_SPEED_1_5
            speed < 1.9 -> CommandButton.ICON_PLAYBACK_SPEED_1_8
            else -> CommandButton.ICON_PLAYBACK_SPEED_2_0
        }
        return button(ACTION_SPEED, meaning, drawable, getString(R.string.listen_speed_now, SpeedSteps.label(speed)), slot)
    }

    /// The custom buttons, placed by [ButtonPlan]. The phone's notification puts the two jumps in the back and forward
    /// slots, as in the official app. Android Auto's small player has room for two: rewind and bookmark take them, and
    /// the forward jump and the speed go to the overflow.
    private fun buttons(forCar: Boolean): ImmutableList<CommandButton> = buttonsFor(ButtonPlan.place(forCar))

    private fun buttonsFor(plan: List<Placement>): ImmutableList<CommandButton> {
        val s = ListenGraph.store(this).settings
        val marked = engine.isBookmarkedNow()
        fun slot(p: PlayerSlot) = when (p) {
            PlayerSlot.BACK -> CommandButton.SLOT_BACK
            PlayerSlot.FORWARD -> CommandButton.SLOT_FORWARD
            PlayerSlot.OVERFLOW -> CommandButton.SLOT_OVERFLOW
        }
        val out = ImmutableList.builder<CommandButton>()
        for (placement in plan) {
            val where = slot(placement.slot)
            out.add(
                when (placement.button) {
                    PlayerButton.BACK -> button(
                        ACTION_JUMP_BACK, JumpIcons.meaningBack(s.jumpBackSeconds), JumpIcons.notifBack(s.jumpBackSeconds),
                        getString(R.string.listen_jump_back, s.jumpBackSeconds), where,
                    )
                    PlayerButton.FORWARD -> button(
                        ACTION_JUMP_FORWARD, JumpIcons.meaningForward(s.jumpForwardSeconds), JumpIcons.notifForward(s.jumpForwardSeconds),
                        getString(R.string.listen_jump_forward, s.jumpForwardSeconds), where,
                    )
                    PlayerButton.SPEED -> speedButton(engine.speedNow(), where)
                    PlayerButton.BOOKMARK -> button(
                        ACTION_BOOKMARK,
                        if (marked) CommandButton.ICON_BOOKMARK_FILLED else CommandButton.ICON_BOOKMARK_UNFILLED,
                        if (marked) R.drawable.ic_notif_bookmark_filled else R.drawable.ic_notif_bookmark,
                        getString(R.string.listen_bookmark), where,
                    )
                },
            )
        }
        return out.build()
    }

    /// Android Auto connects through the old media-browser service, and Media3 hands such a (legacy) controller only the
    /// session's own button preferences, which are also what its notification controller carries: a set made for one
    /// controller never reaches Android Auto, and one made for the notification controller replaces the session's. So the
    /// session carries the car's layout (rewind and bookmark in the two slots of the small player), for every controller,
    /// and the phone's notification is built from the phone layout by [PhoneLayoutNotificationProvider] instead.
    private fun carPlan(): List<Placement> {
        val c = ListenGraph.store(this).settings
        return ButtonPlan.sessionWide(c.carBack, c.carForward)
    }

    private fun updateButtons() {
        val s = session ?: return
        s.setMediaButtonPreferences(buttonsFor(carPlan()))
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
                .setMediaButtonPreferences(buttonsFor(carPlan()))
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
            // A tapped book or a voice request starts that book at the server's position (see BrowseHost);
            // anything else, such as the playing book's chapters, takes Media3's default path.
            if (browse.isOurs(mediaItems)) return browse.resolve(mediaItems)
            return super.onSetMediaItems(mediaSession, controller, mediaItems, startIndex, startPositionMs)
        }

        override fun onAddMediaItems(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
            mediaItems: MutableList<MediaItem>,
        ): ListenableFuture<MutableList<MediaItem>> {
            if (!browse.isOurs(mediaItems)) return super.onAddMediaItems(mediaSession, controller, mediaItems)
            return Futures.transform(browse.resolve(mediaItems), { r -> r!!.mediaItems.toMutableList() }, MoreExecutors.directExecutor())
        }

        override fun onGetLibraryRoot(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            params: MediaLibraryService.LibraryParams?,
        ): ListenableFuture<LibraryResult<MediaItem>> = browse.root(params)

        override fun onGetItem(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            mediaId: String,
        ): ListenableFuture<LibraryResult<MediaItem>> = browse.item(mediaId)

        override fun onGetChildren(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            parentId: String,
            page: Int,
            pageSize: Int,
            params: MediaLibraryService.LibraryParams?,
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> = browse.children(parentId, page, pageSize, params)

        override fun onSearch(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            query: String,
            params: MediaLibraryService.LibraryParams?,
        ): ListenableFuture<LibraryResult<Void>> = browse.search(session, browser, query, params)

        override fun onGetSearchResult(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            query: String,
            page: Int,
            pageSize: Int,
            params: MediaLibraryService.LibraryParams?,
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> = browse.searchResult(query, page, pageSize, params)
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
