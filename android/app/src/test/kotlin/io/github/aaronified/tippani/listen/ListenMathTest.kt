package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ListenMathTest {
    private val chapters = listOf(
        Chapter("One", 0.0, 100.0),
        Chapter("Two", 100.0, 250.0),
        Chapter("Three", 250.0, 400.0),
    )

    @Test
    fun indexAtFindsTheChapterHoldingThePosition() {
        assertEquals(0, ChapterMath.indexAt(chapters, 0.0))
        assertEquals(0, ChapterMath.indexAt(chapters, 99.9))
        assertEquals(1, ChapterMath.indexAt(chapters, 100.0))
        assertEquals(2, ChapterMath.indexAt(chapters, 399.0))
        assertEquals(2, ChapterMath.indexAt(chapters, 9999.0))
        assertEquals(0, ChapterMath.indexAt(chapters, -5.0))
        assertEquals(-1, ChapterMath.indexAt(emptyList(), 10.0))
    }

    @Test
    fun aBookWithNoChaptersIsOneItemSpanningTheBook() {
        val e = ChapterMath.effective(emptyList(), "Dust of Dreams", 3600.0)
        assertEquals(1, e.size)
        assertEquals("Dust of Dreams", e[0].title)
        assertEquals(3600.0, e[0].length, 0.0)
        assertEquals(chapters, ChapterMath.effective(chapters, "x", 1.0))
    }

    @Test
    fun previousWithinFourSecondsGoesToTheChapterBefore() {
        assertEquals(0.0, ChapterMath.previousTarget(chapters, 103.0), 0.0)
        assertEquals(0.0, ChapterMath.previousTarget(chapters, 104.0), 0.0)
        // Past four seconds it restarts the current chapter.
        assertEquals(100.0, ChapterMath.previousTarget(chapters, 104.5), 0.0)
        assertEquals(100.0, ChapterMath.previousTarget(chapters, 200.0), 0.0)
    }

    @Test
    fun previousInTheFirstChapterRestartsIt() {
        assertEquals(0.0, ChapterMath.previousTarget(chapters, 2.0), 0.0)
        assertEquals(0.0, ChapterMath.previousTarget(chapters, 50.0), 0.0)
        assertEquals(0.0, ChapterMath.previousTarget(emptyList(), 50.0), 0.0)
    }

    @Test
    fun nextIsTheFirstChapterStartingAfterThePosition() {
        assertEquals(100.0, ChapterMath.nextTarget(chapters, 0.0)!!, 0.0)
        assertEquals(250.0, ChapterMath.nextTarget(chapters, 100.0)!!, 0.0)
        assertEquals(250.0, ChapterMath.nextTarget(chapters, 249.0)!!, 0.0)
        assertNull(ChapterMath.nextTarget(chapters, 250.0))
        assertNull(ChapterMath.nextTarget(chapters, 399.0))
    }

    @Test
    fun skipFollowsTheDirection() {
        assertEquals(250.0, ChapterMath.skipTarget(chapters, 120.0, 1)!!, 0.0)
        assertEquals(100.0, ChapterMath.skipTarget(chapters, 120.0, -1)!!, 0.0)
        assertNull(ChapterMath.skipTarget(chapters, 300.0, 1))
    }

    @Test
    fun aChapterRelativeSeekIsClampedInsideTheChapter() {
        val c = chapters[1]
        assertEquals(130.0, ChapterMath.toBook(c, 30.0), 0.0)
        assertEquals(100.0, ChapterMath.toBook(c, -10.0), 0.0)
        assertEquals(250.0, ChapterMath.toBook(c, 9999.0), 0.0)
        // The same seek twice gives the same place.
        assertEquals(ChapterMath.toBook(c, 30.0), ChapterMath.toBook(c, 30.0), 0.0)
    }

    @Test
    fun autoRewindSteps() {
        assertEquals(0.0, AutoRewind.seconds(9_999), 0.0)
        assertEquals(3.0, AutoRewind.seconds(10_000), 0.0)
        assertEquals(3.0, AutoRewind.seconds(59_999), 0.0)
        assertEquals(10.0, AutoRewind.seconds(60_000), 0.0)
        assertEquals(20.0, AutoRewind.seconds(5 * 60_000L), 0.0)
        assertEquals(29.5, AutoRewind.seconds(30 * 60_000L), 0.0)
        assertEquals(29.5, AutoRewind.seconds(10 * 3600_000L), 0.0)
    }

    @Test
    fun autoRewindNeverGoesBeforeTheChapterStart() {
        // 20 s rewind would reach 105, but the chapter starts at 110.
        assertEquals(110.0, AutoRewind.resumeFrom(125.0, 10 * 60_000L, 110.0), 0.0)
        assertEquals(105.0, AutoRewind.resumeFrom(125.0, 10 * 60_000L, 0.0), 0.0)
        assertEquals(125.0, AutoRewind.resumeFrom(125.0, 5_000, 0.0), 0.0)
        assertEquals(0.0, AutoRewind.resumeFrom(5.0, 3600_000L, 0.0), 0.0)
    }

    @Test
    fun sleepFadeRunsFromOneToTenPercentOverTheLastMinute() {
        assertEquals(1f, SleepMath.volume(300.0, false), 0f)
        assertEquals(1f, SleepMath.volume(60.0, false), 0f)
        assertEquals(0.55f, SleepMath.volume(30.0, false), 0.001f)
        assertEquals(0.1f, SleepMath.volume(0.0, false), 0.001f)
        assertEquals(0.1f, SleepMath.volume(-3.0, false), 0.001f)
        assertEquals(1f, SleepMath.volume(5.0, true), 0f)
    }

    @Test
    fun endOfChapterUsesTheNextChapterWhenUnderTenSecondsRemain() {
        assertEquals(250.0, SleepMath.endOfChapterTarget(chapters, 150.0)!!, 0.0)
        assertEquals(250.0, SleepMath.endOfChapterTarget(chapters, 239.9)!!, 0.0)
        assertEquals(400.0, SleepMath.endOfChapterTarget(chapters, 240.5)!!, 0.0)
        // The last chapter has no next one.
        assertEquals(400.0, SleepMath.endOfChapterTarget(chapters, 395.0)!!, 0.0)
        assertNull(SleepMath.endOfChapterTarget(emptyList(), 1.0))
    }

    @Test
    fun adjustingTheTimerNeverGoesBelowZero() {
        assertEquals(900, SleepMath.adjust(600, 5))
        assertEquals(300, SleepMath.adjust(600, -5))
        assertEquals(0, SleepMath.adjust(100, -5))
    }

    @Test
    fun syncIntervalAndStartRules() {
        assertEquals(15_000L, SyncRules.intervalMs(false))
        assertEquals(60_000L, SyncRules.intervalMs(true))
        assertEquals(0.0, SyncRules.startPosition(3598.0, 3600.0), 0.0)
        assertEquals(3590.0, SyncRules.startPosition(3590.0, 3600.0), 0.0)
        assertEquals(0.0, SyncRules.startPosition(-4.0, 3600.0), 0.0)
        assertTrue(SyncRules.FAILURES_BEFORE_ERROR == 2)
    }

    @Test
    fun progressText() {
        assertEquals(41, Progress.percent(41.0, 100.0))
        assertEquals(0, Progress.percent(5.0, 0.0))
        assertEquals("5 h 20 m", Progress.left(5 * 3600 + 20 * 60.0))
        assertEquals("12 m", Progress.left(12 * 60.0))
        assertEquals("40 s", Progress.left(40.0))
    }
}
