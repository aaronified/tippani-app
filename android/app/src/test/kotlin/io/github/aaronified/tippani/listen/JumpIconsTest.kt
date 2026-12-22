package io.github.aaronified.tippani.listen

import androidx.media3.session.CommandButton
import io.github.aaronified.tippani.R
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class JumpIconsTest {
    @Test
    fun everyLengthTheSettingsOfferHasItsOwnPictureInEachPlace() {
        val back = JumpIcons.SECONDS.map { JumpIcons.notifBack(it) }
        val forward = JumpIcons.SECONDS.map { JumpIcons.notifForward(it) }
        val widgetBack = JumpIcons.SECONDS.map { JumpIcons.widgetBack(it) }
        val widgetForward = JumpIcons.SECONDS.map { JumpIcons.widgetForward(it) }
        for (set in listOf(back, forward, widgetBack, widgetForward)) {
            assertEquals("a picture for each length, no two alike", JumpIcons.SECONDS.size, set.toSet().size)
        }
        // none of them is the ring with no number
        assertTrue(back.none { it == R.drawable.ic_notif_replay })
        assertTrue(forward.none { it == R.drawable.ic_notif_forward })
        assertTrue(widgetBack.none { it == R.drawable.ic_widget_replay })
        assertTrue(widgetForward.none { it == R.drawable.ic_widget_forward })
    }

    @Test
    fun anExactLengthGetsItsNumber() {
        assertEquals(R.drawable.ic_notif_replay_10, JumpIcons.notifBack(10))
        assertEquals(R.drawable.ic_notif_forward_30, JumpIcons.notifForward(30))
        assertEquals(R.drawable.ic_widget_replay_5, JumpIcons.widgetBack(5))
        assertEquals(R.drawable.ic_widget_forward_60, JumpIcons.widgetForward(60))
    }

    @Test
    fun theThreeDigitLengthsAreTheirOwnPictures() {
        assertEquals(R.drawable.ic_notif_replay_120, JumpIcons.notifBack(120))
        assertEquals(R.drawable.ic_notif_replay_300, JumpIcons.notifBack(300))
        assertEquals(R.drawable.ic_notif_forward_120, JumpIcons.notifForward(120))
        assertEquals(R.drawable.ic_notif_forward_300, JumpIcons.notifForward(300))
        assertEquals(R.drawable.ic_widget_replay_120, JumpIcons.widgetBack(120))
        assertEquals(R.drawable.ic_widget_forward_300, JumpIcons.widgetForward(300))
    }

    @Test
    fun aLengthNotOnTheListGetsTheRingWithNoNumberNotANeighbour() {
        for (odd in listOf(0, 1, 7, 25, 45, 90, 600, -10)) {
            assertEquals(R.drawable.ic_notif_replay, JumpIcons.notifBack(odd))
            assertEquals(R.drawable.ic_notif_forward, JumpIcons.notifForward(odd))
            assertEquals(R.drawable.ic_widget_replay, JumpIcons.widgetBack(odd))
            assertEquals(R.drawable.ic_widget_forward, JumpIcons.widgetForward(odd))
        }
    }

    @Test
    fun listedSaysWhichLengthsHaveAPicture() {
        assertEquals(30, JumpIcons.listed(30))
        assertEquals(null, JumpIcons.listed(31))
    }

    @Test
    fun mediaHasItsOwnMeaningForFiveTenFifteenAndThirtySecondsAndAPlainOneForTheRest() {
        assertEquals(CommandButton.ICON_SKIP_BACK_5, JumpIcons.meaningBack(5))
        assertEquals(CommandButton.ICON_SKIP_BACK_30, JumpIcons.meaningBack(30))
        assertEquals(CommandButton.ICON_SKIP_BACK, JumpIcons.meaningBack(120))
        assertEquals(CommandButton.ICON_SKIP_FORWARD_15, JumpIcons.meaningForward(15))
        assertEquals(CommandButton.ICON_SKIP_FORWARD, JumpIcons.meaningForward(300))
        assertNotEquals(JumpIcons.meaningBack(10), JumpIcons.meaningBack(30))
    }

    /// The list is the player settings' own (`ListenPrefs.jumpChoices`): when one changes, the other must too, or a
    /// length the reader can pick would get no number.
    @Test
    fun theLengthsAreTheOnesTheSettingsScreenOffers() {
        val dart = File("../../lib/listen/player/listen_prefs.dart")
        if (!dart.exists()) return // run from another folder: the generator's list is the other check
        val line = dart.readLines().first { it.contains("jumpChoices") }
        val offered = Regex("[0-9]+").findAll(line.substringAfter("=")).map { it.value.toInt() }.toList()
        assertEquals(offered, JumpIcons.SECONDS.toList())
    }
}
