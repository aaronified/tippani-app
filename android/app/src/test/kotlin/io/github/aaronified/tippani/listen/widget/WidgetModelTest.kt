package io.github.aaronified.tippani.listen.widget

import io.github.aaronified.tippani.listen.LastBook
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetTextTest {
    @Test
    fun lastBookmarkIsBlankWithNone() {
        assertEquals("", WidgetText.lastBookmark(null, "Chapter 1", "words"))
    }

    @Test
    fun lastBookmarkNamesTheMomentAndTheChapter() {
        assertEquals("3:42:10 \u00B7 Chapter 14", WidgetText.lastBookmark(13330, " Chapter 14 ", null))
        assertEquals("0:05", WidgetText.lastBookmark(5, null, "  "))
    }

    @Test
    fun lastBookmarkQuotesTheWordsInOneLineAndCutsThem() {
        assertEquals("1:35: \u201CIt was\nthe best\u201D".replace("\n", " "), WidgetText.lastBookmark(95, null, "It was\nthe   best"))
        val long = WidgetText.lastBookmark(95, null, "x".repeat(300))
        assertTrue(long.length <= WidgetText.MAX_LAST)
        assertTrue(long.endsWith("\u2026"))
    }

    @Test
    fun shortTextIsKept() {
        assertEquals("Dune", WidgetText.truncate("  Dune ", 60))
    }

    @Test
    fun longTextIsCutWithAnEllipsisAtTheLimit() {
        val t = WidgetText.truncate("a".repeat(100), 10)
        assertEquals(10, t.length)
        assertTrue(t.endsWith("…"))
    }

    @Test
    fun aCutNeverSplitsASurrogatePair() {
        // "ab" then a 2-char emoji: cutting at 3 would leave half of it.
        val t = WidgetText.truncate("ab😀cdef", 4)
        assertEquals("ab…", t)
    }

    @Test
    fun subtitleJoinsChapterAndAuthor() {
        assertEquals("Chapter 3 · Frank Herbert", WidgetText.subtitle("Chapter 3", "Frank Herbert"))
    }

    @Test
    fun subtitleLeavesOutBlankParts() {
        assertEquals("Frank Herbert", WidgetText.subtitle(null, "Frank Herbert"))
        assertEquals("Frank Herbert", WidgetText.subtitle("  ", "Frank Herbert"))
        assertEquals("Chapter 3", WidgetText.subtitle("Chapter 3", ""))
        assertEquals("", WidgetText.subtitle(null, null))
    }

    @Test
    fun subtitleIsTruncated() {
        assertEquals(WidgetText.MAX_SUBTITLE, WidgetText.subtitle("c".repeat(80), "author").length)
    }

    @Test
    fun clockFormatsMinutesAndHours() {
        assertEquals("0:00", WidgetText.clock(0))
        assertEquals("4:07", WidgetText.clock(247))
        assertEquals("1:02:03", WidgetText.clock(3723))
        assertEquals("0:00", WidgetText.clock(-5))
    }
}

class WidgetStateFactoryTest {
    private val last = LastBook("id1", "Old Book", "Old Author", "http://x/cover", 10.0, 100.0, emptyList(), emptyList(), "direct")

    private fun snapshot(index: Int = 1, playing: Boolean = true, marked: Boolean = false) = mapOf<String, Any?>(
        "itemId" to "id2",
        "title" to "Dune",
        "author" to "Frank Herbert",
        "coverUrl" to "http://x/c2",
        "playing" to playing,
        "buffering" to false,
        "chapterIndex" to index,
        "chapters" to listOf(mapOf("title" to "One"), mapOf("title" to "Two")),
        "bookmarkedNow" to marked,
    )

    @Test
    fun aLoadedBookShowsChapterAndAuthor() {
        val s = WidgetStateFactory.from(snapshot(), last, true)
        assertEquals(WidgetKind.BOOK, s.kind)
        assertEquals("Dune", s.title)
        assertEquals("Two · Frank Herbert", s.subtitle)
        assertEquals("http://x/c2", s.coverUrl)
        assertTrue(s.playing)
    }

    @Test
    fun aChapterlessBookShowsTheAuthorOnly() {
        assertEquals("Frank Herbert", WidgetStateFactory.from(snapshot(index = -1), last, true).subtitle)
    }

    @Test
    fun bufferingCountsAsPlaying() {
        val s = WidgetStateFactory.from(snapshot(playing = false) + ("buffering" to true), last, true)
        assertTrue(s.playing)
    }

    @Test
    fun theBookmarkedFlagFollowsTheSnapshot() {
        assertTrue(WidgetStateFactory.from(snapshot(marked = true), null, true).bookmarked)
    }

    @Test
    fun withNothingLoadedTheLastBookIsShownPaused() {
        val s = WidgetStateFactory.from(null, last, true)
        assertEquals(WidgetKind.LAST_BOOK, s.kind)
        assertEquals("Old Book", s.title)
        assertEquals("Old Author", s.subtitle)
        assertEquals(false, s.playing)
    }

    @Test
    fun withNoAccountTheWidgetSaysSignIn() {
        assertEquals(WidgetKind.SIGNED_OUT, WidgetStateFactory.from(null, last, false).kind)
    }

    @Test
    fun signedInWithNoBookIsNothing() {
        assertEquals(WidgetKind.NOTHING, WidgetStateFactory.from(null, null, true).kind)
    }

    @Test
    fun anUnchangedSnapshotGivesAnEqualState() {
        assertEquals(WidgetStateFactory.from(snapshot(), null, true), WidgetStateFactory.from(snapshot(), null, true))
        assertTrue(WidgetStateFactory.from(snapshot(), null, true) != WidgetStateFactory.from(snapshot(playing = false), null, true))
    }
}

class UpdateThrottleTest {
    private var now = 5000L
    private val throttle = UpdateThrottle(1000) { now }

    @Test
    fun theFirstUpdateIsAllowed() {
        assertEquals(0L, throttle.delayUntilAllowed())
    }

    @Test
    fun asecondWithinASecondWaitsForTheRest() {
        throttle.delayUntilAllowed()
        now += 300
        assertEquals(700L, throttle.delayUntilAllowed())
    }

    @Test
    fun aRefusedUpdateDoesNotMoveTheWindow() {
        throttle.delayUntilAllowed()
        now += 300
        throttle.delayUntilAllowed()
        now += 700
        assertEquals(0L, throttle.delayUntilAllowed())
    }

    @Test
    fun anAllowedUpdateStartsANewWindow() {
        throttle.delayUntilAllowed()
        now += 1000
        assertEquals(0L, throttle.delayUntilAllowed())
        now += 1
        assertEquals(999L, throttle.delayUntilAllowed())
    }
}

class CoverSizingTest {
    @Test
    fun aCoverIsFarUnderTheBinderLimit() {
        assertTrue(CoverSizing.MAX_BYTES <= 1024 * 1024 / 4)
    }

    @Test
    fun fitKeepsTheShapeAndCapsTheLongSide() {
        assertEquals(256 to 128, CoverSizing.fit(1024, 512))
        assertEquals(128 to 256, CoverSizing.fit(500, 1000))
        assertEquals(100 to 80, CoverSizing.fit(100, 80))
    }

    @Test
    fun sampleSizeKeepsTheLargerSideAtLeastTheTarget() {
        assertEquals(1, CoverSizing.sampleSize(300, 300))
        assertEquals(4, CoverSizing.sampleSize(1200, 800))
        assertEquals(1, CoverSizing.sampleSize(100, 100))
    }
}

class ActionRouterTest {
    private class FakeEngine(var loaded: Boolean, var restorable: Boolean = false, var playing: Boolean = false, var bookmarkAt: Int? = 42) : WidgetEngine {
        val calls = ArrayList<String>()
        override fun isLoaded() = loaded
        override fun restoreLast(): Boolean {
            calls += "restore"
            if (restorable) loaded = true
            return restorable
        }

        override fun isPlaying() = playing
        override fun play() {
            calls += "play"
        }

        override fun pause() {
            calls += "pause"
        }

        override fun jumpBack() {
            calls += "back"
        }

        override fun jumpForward() {
            calls += "forward"
        }

        override fun bookmark(done: (Int?) -> Unit) {
            calls += "bookmark"
            done(bookmarkAt)
        }
    }

    private fun run(e: FakeEngine, a: WidgetAction): ActionOutcome? {
        var out: ActionOutcome? = null
        ActionRouter(e).route(a) { out = it }
        return out
    }

    @Test
    fun playPauseTogglesALoadedBook() {
        val paused = FakeEngine(loaded = true, playing = false)
        assertEquals(ActionOutcome.Done, run(paused, WidgetAction.PLAY_PAUSE))
        assertEquals(listOf("play"), paused.calls)
        val playing = FakeEngine(loaded = true, playing = true)
        run(playing, WidgetAction.PLAY_PAUSE)
        assertEquals(listOf("pause"), playing.calls)
    }

    @Test
    fun playWithNothingLoadedRestoresTheLastBookThenPlays() {
        val e = FakeEngine(loaded = false, restorable = true)
        assertEquals(ActionOutcome.Done, run(e, WidgetAction.PLAY_PAUSE))
        assertEquals(listOf("restore", "play"), e.calls)
    }

    @Test
    fun playWithNothingToRestoreOpensTheApp() {
        val e = FakeEngine(loaded = false, restorable = false)
        assertEquals(ActionOutcome.OpenApp, run(e, WidgetAction.PLAY_PAUSE))
        assertEquals(listOf("restore"), e.calls)
    }

    @Test
    fun jumpsCallTheEngine() {
        val e = FakeEngine(loaded = true)
        run(e, WidgetAction.JUMP_BACK)
        run(e, WidgetAction.JUMP_FORWARD)
        assertEquals(listOf("back", "forward"), e.calls)
    }

    @Test
    fun aJumpWithNothingLoadedOpensTheApp() {
        assertEquals(ActionOutcome.OpenApp, run(FakeEngine(loaded = false), WidgetAction.JUMP_BACK))
    }

    @Test
    fun bookmarkReportsTheSecond() {
        val e = FakeEngine(loaded = true, bookmarkAt = 247)
        assertEquals(ActionOutcome.Bookmarked(247), run(e, WidgetAction.BOOKMARK))
        assertEquals(listOf("bookmark"), e.calls)
    }

    @Test
    fun bookmarkWithNothingLoadedNeverRestoresOrBookmarks() {
        val e = FakeEngine(loaded = false, restorable = true)
        assertEquals(ActionOutcome.NothingPlaying, run(e, WidgetAction.BOOKMARK))
        assertTrue(e.calls.isEmpty())
    }

    @Test
    fun bookmarkWithNoPositionIsNothingPlaying() {
        assertEquals(ActionOutcome.NothingPlaying, run(FakeEngine(loaded = true, bookmarkAt = null), WidgetAction.BOOKMARK))
    }

    @Test
    fun everyActionRoundTripsThroughItsIntentAction() {
        for (a in WidgetAction.entries) assertEquals(a, WidgetAction.fromWire(a.wire))
        assertNull(WidgetAction.fromWire("android.intent.action.VIEW"))
        assertNull(WidgetAction.fromWire(null))
    }
}
