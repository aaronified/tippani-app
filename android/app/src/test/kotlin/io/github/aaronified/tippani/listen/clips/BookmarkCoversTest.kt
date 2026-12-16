package io.github.aaronified.tippani.listen.clips

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// The player's bookmark mark is lit for the whole of a bookmark: the chosen portion, else the clip, else the second pressed.
class BookmarkCoversTest {
    private fun row(
        pos: Double = 100.0,
        clipStart: Double? = null,
        clipSeconds: Double? = null,
        portionStart: Double? = null,
        portionEnd: Double? = null,
    ) = BookmarkRow(
        "u", "i", "t", "a", positionSeconds = pos, createdAt = 1,
        clipStart = clipStart, clipSeconds = clipSeconds, portionStart = portionStart, portionEnd = portionEnd,
    )

    @Test
    fun aBookmarkWithNothingElseCoversTheSecondItWasPressedIn() {
        val r = row()
        assertTrue(r.covers(100.4))
        assertFalse(r.covers(101.0))
        assertFalse(r.covers(99.9))
    }

    @Test
    fun theClipWindowIsCoveredWhenNoPortionWasChosen() {
        val r = row(clipStart = 10.0, clipSeconds = 120.0)
        assertTrue(r.covers(10.0))
        assertTrue(r.covers(129.9))
        assertFalse(r.covers(130.0))
        assertFalse(r.covers(9.9))
    }

    @Test
    fun theChosenPortionWinsOverTheClip() {
        val r = row(clipStart = 10.0, clipSeconds = 120.0, portionStart = 40.0, portionEnd = 60.0)
        assertTrue(r.covers(50.0))
        assertFalse(r.covers(20.0))
        assertFalse(r.covers(100.0))
    }

    @Test
    fun aPendingBookmarkCoversTheWindowTheClipWillTake() {
        val r = row()
        assertTrue(r.covers(70.0, 30, 30))
        assertTrue(r.covers(130.5, 30, 30))
        assertFalse(r.covers(69.9, 30, 30))
        assertFalse(r.covers(131.0, 30, 30))
    }
}
