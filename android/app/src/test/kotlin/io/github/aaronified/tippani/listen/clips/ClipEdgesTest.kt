package io.github.aaronified.tippani.listen.clips

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// The first and last sounds of a line (#435): the audio the model is given, the time of the first word it reads in it,
/// and when a played stretch is over. The voice detector, the model and the player are not run here.
class ChunkRoomTest {
    private fun windows(vararg chunks: List<Span>, clip: Double = 120.0) = ChunkPacker.windows(chunks.toList(), clip)

    @Test
    fun aShortFirstWordTheDetectorStartedAfterIsStillGivenToTheModel() {
        // "Not" and its stop take a third of a second before the piece the detector reports.
        val w = windows(listOf(Span(10.0, 14.0))).single()
        assertEquals(9.5, w.start, 1e-9)
        assertEquals(14.35, w.end, 1e-9)
    }

    @Test
    fun theRoomStaysInsideTheClip() {
        val w = windows(listOf(Span(0.2, 9.9)), clip = 10.0).single()
        assertEquals(0.0, w.start, 1e-9)
        assertEquals(10.0, w.end, 1e-9)
    }

    @Test
    fun neighboursNeverShareAudio() {
        for (pause in listOf(0.0, 0.1, 0.3, 0.6, 0.85, 3.0)) {
            val (a, b) = windows(listOf(Span(1.0, 20.0)), listOf(Span(20.0 + pause, 40.0)))
            assertTrue("pause $pause", a.end <= b.start + 1e-9)
            // No less than the 0.15 s each had before, wherever the pause holds that twice.
            if (pause >= 0.3) assertTrue("pause $pause", a.end >= 20.15 - 1e-9 && b.start <= 20.0 + pause - 0.15 + 1e-9)
        }
        // A pause shorter than both rooms is read to its last moment, by one side or the other.
        val (a, b) = windows(listOf(Span(1.0, 20.0)), listOf(Span(20.6, 40.0)))
        assertEquals(20.3, a.end, 1e-9)
        assertEquals(20.3, b.start, 1e-9)
        // A long one gives both their full room.
        val (c, d) = windows(listOf(Span(1.0, 20.0)), listOf(Span(23.0, 40.0)))
        assertEquals(20.35, c.end, 1e-9)
        assertEquals(22.5, d.start, 1e-9)
    }

    @Test
    fun theRoomNeverTakesAChunkPastWhatTheModelReads() {
        for (length in listOf(28.0, 28.9, 29.4)) {
            val w = windows(listOf(Span(10.0, 10.0 + length))).single()
            assertTrue("$length", w.length <= ChunkPacker.MAX_WINDOW + 1e-9)
            assertTrue("$length", w.start <= 10.0 && w.end >= 10.0 + length)
        }
    }
}

class FirstWordTest {
    private fun words(text: String, offset: Double, spans: List<Span>, vararg starts: Float) =
        WordTimes.fromTokens(text, text.split(" ").map { " $it" }, starts, FloatArray(0), offset, spans)!!

    @Test
    fun theFirstWordDoesNotStartInTheSilenceBeforeIt() {
        // The model puts the first word at 0 of what it was given, which begins half a second before the speech.
        val w = words("We can wait.", 9.5, listOf(Span(10.0, 12.0)), 0f, 0.8f, 1.1f)
        assertEquals(9.85, w[0].start, 1e-6)
        assertEquals(10.3, w[0].end, 1e-6)
        assertEquals(10.3, w[1].start, 1e-6)
    }

    @Test
    fun aWordTheDetectorMissedKeepsATimeBeforeTheSpeech() {
        // "Not" lies before the piece; "to" is where the detector began.
        val w = words("Not to accept uncritically.", 9.5, listOf(Span(10.0, 12.0)), 0f, 0.5f, 0.7f, 1.2f)
        assertEquals("Not", w[0].text)
        assertEquals(9.85, w[0].start, 1e-6)
        assertEquals(10.0, w[0].end, 1e-6)
        // And when the second word is before the speech too, the first is held to just before it.
        val two = words("Not to accept uncritically.", 9.5, listOf(Span(10.0, 12.0)), 0f, 0.3f, 0.7f, 1.2f)
        assertEquals(9.65, two[0].start, 1e-6)
        assertEquals(9.8, two[0].end, 1e-6)
    }

    @Test
    fun aRealPauseBetweenTwoChunksStillEndsTheSentence() {
        val first = words("It ended.", 0.0, listOf(Span(0.0, 5.0)), 4f, 4.4f)
        // 0.9 s of pause: the second chunk's audio begins half a second before its speech.
        val second = words("And then it rained.", 5.4, listOf(Span(5.9, 9.0)), 0f, 1f, 1.3f, 1.5f)
        val s = SentenceBuilder.build(listOf(ChunkWords(first), ChunkWords(second)), 9.5)
        assertEquals(listOf("It ended.", "And then it rained."), s.map { it.text })
    }
}

class ClipStopTest {
    @Test
    fun aStretchIsNotOverUntilThePlayerHasReachedItsEnd() {
        // Its length has passed, but sound began 400 ms late and the last of it has not been played.
        assertEquals(50L, ClipStop.nextLook(positionMs = 5600, endMs = 6000, waitedMs = 2000, lengthMs = 2000))
        assertEquals(20L, ClipStop.nextLook(5980, 6000, 2380, 2000))
        assertNull(ClipStop.nextLook(6000, 6000, 2400, 2000))
        assertNull(ClipStop.nextLook(6030, 6000, 2400, 2000))
    }

    @Test
    fun aPlayerThatNeverGetsThereIsStillStopped() {
        assertEquals(50L, ClipStop.nextLook(0, 6000, 2000 + ClipStop.GRACE_MS - 1, 2000))
        assertNull(ClipStop.nextLook(0, 6000, 2000 + ClipStop.GRACE_MS, 2000))
    }
}
