package io.github.aaronified.tippani.listen

import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.SimpleBasePlayer
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import kotlin.math.max
import kotlin.math.min

/// A book as the player knows it: its chapters (never empty) and its audio files with their offsets.
class PlayableBook(
    val itemId: String,
    val title: String,
    val author: String,
    val coverUrl: String?,
    val duration: Double,
    chapters: List<Chapter>,
    val tracks: List<AbsTrackInfo>,
    val playMethod: String,
) {
    val chapters: List<Chapter> = ChapterMath.effective(chapters, title, duration)

    /// True when the book had no chapters of its own and one was made to span it.
    val chapterless: Boolean = chapters.isEmpty()

    /// Seconds in the whole book of the real player's position.
    fun position(real: Player): Double {
        if (tracks.isEmpty() || real.mediaItemCount == 0) return 0.0
        val i = real.currentMediaItemIndex.coerceIn(0, tracks.size - 1)
        return tracks[i].offset + max(0L, real.currentPosition) / 1000.0
    }

    fun bufferedPosition(real: Player): Double {
        if (tracks.isEmpty() || real.mediaItemCount == 0) return 0.0
        val i = real.currentMediaItemIndex.coerceIn(0, tracks.size - 1)
        return tracks[i].offset + max(0L, real.bufferedPosition) / 1000.0
    }

    /// Moves the real player to [seconds] in the whole book. Cheap and idempotent.
    fun seek(real: Player, seconds: Double) {
        if (tracks.isEmpty()) return
        val s = ChapterMath.clamp(seconds, 0.0, if (duration > 0) duration else seconds)
        var idx = 0
        for (i in tracks.indices) if (tracks[i].offset <= s) idx = i else break
        real.seekTo(idx, ((s - tracks[idx].offset) * 1000).toLong().coerceAtLeast(0))
    }

    fun chapterItem(i: Int, subtitle: String? = null): MediaItem {
        val c = chapters[i]
        val meta = MediaMetadata.Builder()
            .setTitle(c.title.ifEmpty { title })
            .setSubtitle(subtitle)
            .setArtist(author)
            .setAlbumTitle(title)
            .setTrackNumber(i + 1)
            .setTotalTrackCount(chapters.size)
            .setIsBrowsable(false)
            .setIsPlayable(true)
            .setMediaType(MediaMetadata.MEDIA_TYPE_AUDIO_BOOK_CHAPTER)
        // A book with a cover gets the content address this app serves (ArtworkProvider), which Android Auto's small player
        // can open; the cover's own web address is the fallback when the app has no way to make one.
        if (!coverUrl.isNullOrEmpty()) meta.setArtworkUri(ArtworkUris.of(itemId) ?: Uri.parse(coverUrl))
        return MediaItem.Builder().setMediaId("$itemId#$i").setMediaMetadata(meta.build()).build()
    }
}

/// Makes the address of a book's poster for Android Auto. Set once by the engine, which has a context; the chapter items
/// are made where there is none.
object ArtworkUris {
    @Volatile var factory: ((String) -> Uri?)? = null

    fun of(itemId: String): Uri? = factory?.invoke(itemId)
}

/// What the player asks of the engine around play and set-items.
interface ChapterPlayerHooks {
    /// Called just before audio starts, to apply auto-rewind and reopen a session if there is none.
    fun beforePlay()

    /// `stop`: sync a last time and close the session.
    fun onStop()

    /// A controller set a playlist (resumption, or Android Auto picking the last item). The items are
    /// chapters of the stored book, so the engine loads that book and goes to the position.
    fun onSetItems(startIndex: Int, startPositionMs: Long)

    /// True when a stored book can be restored, so the set-items commands are offered.
    fun canRestore(): Boolean

    fun settings(): ListenSettings
}

/// Presents the whole-book ExoPlayer as ONE CHAPTER at a time, so Android Auto draws a chapter-wise seek bar.
///
/// The session sees chapters as the playlist: the title is the chapter's, the duration is its length, the
/// position is relative to its start, and Next and Previous are chapter skips. A seek is mapped to the chapter
/// start plus the position on the real player. Books with no chapters show as one item. Plan-Listen,
/// "The chapter-wise seek bar".
class ChapterPlayer(
    looper: Looper,
    private val real: Player,
    private val hooks: ChapterPlayerHooks,
) : SimpleBasePlayer(looper) {
    private val handler = Handler(looper)
    private var book: PlayableBook? = null
    private var chapterItems: List<MediaItemData> = emptyList()
    private var lastIndex = -1
    private var announceTransition = false

    fun currentBook(): PlayableBook? = book

    fun setBook(b: PlayableBook?) {
        book = b
        lastIndex = -1
        announceTransition = false
        chapterItems = b?.let { bk ->
            bk.chapters.mapIndexed { i, c ->
                MediaItemData.Builder("${bk.itemId}#$i")
                    .setMediaItem(bk.chapterItem(i))
                    .setMediaMetadata(bk.chapterItem(i).mediaMetadata)
                    .setDurationUs((c.length * 1_000_000).toLong())
                    .setIsSeekable(true)
                    .build()
            }
        } ?: emptyList()
        refresh()
    }

    /// Re-reads the real player and tells the session. Call on real-player events.
    fun refresh() {
        handler.removeCallbacks(boundary)
        invalidateState()
        val b = book ?: return
        if (real.isPlaying) {
            val pos = b.position(real)
            val c = b.chapters[ChapterMath.indexAt(b.chapters, pos)]
            val speed = real.playbackParameters.speed.coerceAtLeast(0.1f)
            val delay = (((c.end - pos) / speed) * 1000).toLong() + 20
            handler.postDelayed(boundary, delay.coerceIn(50, 600_000))
        }
    }

    private val boundary = Runnable {
        val b = book ?: return@Runnable
        val i = ChapterMath.indexAt(b.chapters, b.position(real))
        if (i != lastIndex) announceTransition = true
        refresh()
    }

    private fun mapPlaybackState(): Int = when (real.playbackState) {
        Player.STATE_IDLE -> STATE_IDLE
        Player.STATE_BUFFERING -> STATE_BUFFERING
        Player.STATE_READY -> STATE_READY
        else -> STATE_ENDED
    }

    override fun getState(): State {
        val b = book
        val commands = Player.Commands.Builder()
        if (b == null) {
            if (hooks.canRestore()) {
                commands.addAll(
                    Player.COMMAND_SET_MEDIA_ITEM, Player.COMMAND_CHANGE_MEDIA_ITEMS,
                    Player.COMMAND_PLAY_PAUSE, Player.COMMAND_PREPARE,
                )
            }
            return State.Builder().setAvailableCommands(commands.build()).setPlaybackState(STATE_IDLE).build()
        }
        val pos = b.position(real)
        val idx = ChapterMath.indexAt(b.chapters, pos)
        val chapter = b.chapters[idx]
        val last = b.chapters.size - 1
        commands.addAll(
            Player.COMMAND_PLAY_PAUSE, Player.COMMAND_PREPARE, Player.COMMAND_STOP, Player.COMMAND_RELEASE,
            Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM, Player.COMMAND_SEEK_TO_MEDIA_ITEM,
            Player.COMMAND_SEEK_TO_PREVIOUS, Player.COMMAND_GET_CURRENT_MEDIA_ITEM, Player.COMMAND_GET_TIMELINE,
            Player.COMMAND_GET_METADATA, Player.COMMAND_SET_SPEED_AND_PITCH, Player.COMMAND_GET_AUDIO_ATTRIBUTES,
        )
        val wholeBook = carWholeBook()
        // In the whole-book bar there is one item and so no next or previous chapter to offer.
        if (wholeBook) commands.remove(Player.COMMAND_SEEK_TO_PREVIOUS)
        if (!wholeBook && idx > 0) commands.add(Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM)
        if (!wholeBook && idx < last) commands.addAll(Player.COMMAND_SEEK_TO_NEXT, Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)

        val subtitle = "${b.title} · ${Progress.percent(pos, b.duration)}% · ${Progress.left(b.duration - pos)} left"
        val items = chapterItems.toMutableList()
        items[idx] = items[idx].buildUpon()
            .setMediaItem(b.chapterItem(idx, subtitle))
            .setMediaMetadata(b.chapterItem(idx, subtitle).mediaMetadata)
            .build()
        // The whole-book bar: the playlist is one item as long as the book, titled with the chapter being played, and
        // the position is the place in the book.
        val shown = if (wholeBook) {
            listOf(
                MediaItemData.Builder("${b.itemId}#book")
                    .setMediaItem(b.chapterItem(idx, subtitle))
                    .setMediaMetadata(b.chapterItem(idx, subtitle).mediaMetadata)
                    .setDurationUs((b.duration * 1_000_000).toLong())
                    .setIsSeekable(true)
                    .build(),
            )
        } else items
        val shownIndex = if (wholeBook) 0 else idx

        val relMs = if (wholeBook) {
            (ChapterMath.clamp(pos, 0.0, b.duration) * 1000).toLong()
        } else {
            ((ChapterMath.clamp(pos - chapter.start, 0.0, chapter.length)) * 1000).toLong()
        }
        val speed = real.playbackParameters.speed
        val position = if (real.isPlaying) PositionSupplier.getExtrapolating(relMs, speed) else PositionSupplier.getConstant(relMs)
        val bufferedAhead = ((b.bufferedPosition(real) - pos).coerceAtLeast(0.0) * 1000).toLong()

        val builder = State.Builder()
            .setAvailableCommands(commands.build())
            .setPlaylist(shown)
            .setCurrentMediaItemIndex(shownIndex)
            .setContentPositionMs(position)
            .setTotalBufferedDurationMs(PositionSupplier.getConstant(bufferedAhead))
            .setPlaybackState(mapPlaybackState())
            .setPlayWhenReady(real.playWhenReady, Player.PLAY_WHEN_READY_CHANGE_REASON_USER_REQUEST)
            .setPlaybackParameters(real.playbackParameters)
            .setAudioAttributes(real.audioAttributes)
            .setIsLoading(real.isLoading)
            .setMaxSeekToPreviousPositionMs((ChapterMath.PREVIOUS_WINDOW_SECONDS * 1000).toLong())
            .setSeekBackIncrementMs(hooks.settings().jumpBackSeconds * 1000L)
            .setSeekForwardIncrementMs(hooks.settings().jumpForwardSeconds * 1000L)
        real.playerError?.let { builder.setPlayerError(it) }
        if (!wholeBook && announceTransition && lastIndex >= 0 && idx != lastIndex) {
            // Playback crossed a chapter boundary on its own: let the car read the new title and length.
            builder.setPositionDiscontinuity(Player.DISCONTINUITY_REASON_AUTO_TRANSITION, 0)
        }
        announceTransition = false
        lastIndex = idx
        return builder.build()
    }

    override fun handleSetPlayWhenReady(playWhenReady: Boolean): ListenableFuture<*> {
        if (playWhenReady) {
            hooks.beforePlay()
            real.play()
        } else {
            real.pause()
        }
        return Futures.immediateVoidFuture()
    }

    override fun handlePrepare(): ListenableFuture<*> {
        real.prepare()
        return Futures.immediateVoidFuture()
    }

    override fun handleStop(): ListenableFuture<*> {
        hooks.onStop()
        return Futures.immediateVoidFuture()
    }

    override fun handleRelease(): ListenableFuture<*> = Futures.immediateVoidFuture()

    /// True when the car's seek bar follows the whole book (the reader's choice in Listening settings).
    private fun carWholeBook(): Boolean = hooks.settings().carSeek == "book"

    override fun handleSeek(mediaItemIndex: Int, positionMs: Long, seekCommand: Int): ListenableFuture<*> {
        val b = book ?: return Futures.immediateVoidFuture()
        if (carWholeBook()) {
            // one item, so the position is already in the whole book
            b.seek(real, if (positionMs == C.TIME_UNSET) 0.0 else positionMs / 1000.0)
            return Futures.immediateVoidFuture()
        }
        val i = mediaItemIndex.coerceIn(0, b.chapters.size - 1)
        val offset = if (positionMs == C.TIME_UNSET) 0.0 else positionMs / 1000.0
        b.seek(real, ChapterMath.toBook(b.chapters[i], offset))
        // A seek is not an automatic transition.
        lastIndex = i
        return Futures.immediateVoidFuture()
    }

    override fun handleSetPlaybackParameters(playbackParameters: PlaybackParameters): ListenableFuture<*> {
        real.playbackParameters = PlaybackParameters(min(max(playbackParameters.speed, 0.1f), SpeedSteps.MAX.toFloat()))
        return Futures.immediateVoidFuture()
    }

    override fun handleSetMediaItems(mediaItems: MutableList<MediaItem>, startIndex: Int, startPositionMs: Long): ListenableFuture<*> {
        hooks.onSetItems(startIndex, startPositionMs)
        return Futures.immediateVoidFuture()
    }
}
