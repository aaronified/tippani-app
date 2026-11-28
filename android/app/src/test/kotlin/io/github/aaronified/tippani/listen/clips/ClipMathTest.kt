package io.github.aaronified.tippani.listen.clips

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private fun ramp(from: Int, n: Int) = ShortArray(n) { (from + it).toShort() }

class WindowMathTest {
    @Test
    fun theWindowIsClampedToTenAndOneEighty() {
        assertEquals(10, WindowMath.clampSeconds(0))
        assertEquals(90, WindowMath.clampSeconds(90))
        assertEquals(180, WindowMath.clampSeconds(999))
    }

    @Test
    fun theClipStartsBeforeThePressButNotBeforeWhatTheRingHolds() {
        val press = 200L * CLIP_RATE
        assertEquals(press - 90L * CLIP_RATE, WindowMath.startSample(press, 90, 0))
        assertEquals(press - 20L * CLIP_RATE, WindowMath.startSample(press, 90, press - 20L * CLIP_RATE))
        assertEquals(press + 30L * CLIP_RATE, WindowMath.endSample(press, 30))
    }

    @Test
    fun wantedLeadInIsShortenedNearTheStartOfTheBook() {
        assertEquals(90.0, WindowMath.wantedBefore(90, 500.0), 0.0)
        assertEquals(12.5, WindowMath.wantedBefore(90, 12.5), 0.0)
        assertEquals(0.0, WindowMath.wantedBefore(90, -3.0), 0.0)
    }

    @Test
    fun theFileIsSlicedOnlyWhenTheRingFellClearlyShort() {
        assertFalse(WindowMath.needsFileFallback(89.0, 90.0))
        assertFalse(WindowMath.needsFileFallback(88.0, 90.0))
        assertTrue(WindowMath.needsFileFallback(2.0, 90.0))
        assertFalse(WindowMath.needsFileFallback(5.0, 5.0))
    }

    @Test
    fun theFileWindowStaysInsideTheBook() {
        assertEquals(10.0 to 130.0, WindowMath.fileWindow(100.0, 90, 30, 1000.0))
        assertEquals(0.0 to 40.0, WindowMath.fileWindow(10.0, 90, 30, 1000.0))
        assertEquals(960.0 to 1000.0, WindowMath.fileWindow(1050.0.coerceAtMost(1000.0), 40, 30, 1000.0))
    }
}

class PcmResamplerTest {
    @Test
    fun sixteenKilohertzMonoPassesThroughUnchanged() {
        val input = ramp(-5, 100)
        assertArrayEquals(input, PcmResampler(16_000, 1).feed(input))
    }

    @Test
    fun stereoIsAveragedToMono() {
        val stereo = shortArrayOf(100, 200, -50, 50, 7, 8)
        assertArrayEquals(shortArrayOf(150, 0, 8), PcmResampler(16_000, 2).feed(stereo))
    }

    @Test
    fun fortyEightKilohertzStereoGivesAThirdAsManyMonoSamples() {
        val frames = 4800
        val stereo = ShortArray(frames * 2) { 1000 }
        val out = PcmResampler(48_000, 2).feed(stereo)
        assertEquals(1600, out.size)
        assertTrue(out.all { it.toInt() == 1000 })
    }

    @Test
    fun aBoxFilterAveragesTheSamplesInsideEachOutput() {
        // 32 kHz is exactly two inputs per output.
        val out = PcmResampler(32_000, 1).feed(shortArrayOf(0, 100, 200, 400))
        assertArrayEquals(shortArrayOf(50, 300), out)
    }

    @Test
    fun aSlowSourceIsHeldToFillTheGaps() {
        val out = PcmResampler(8_000, 1).feed(shortArrayOf(10, 20))
        assertArrayEquals(shortArrayOf(10, 10, 20, 20), out)
    }

    @Test
    fun feedingInBlocksGivesTheSameSamplesAsFeedingAtOnce() {
        val input = ShortArray(44_100) { ((it * 37) % 2000 - 1000).toShort() }
        val whole = PcmResampler(44_100, 1).feed(input)
        val r = PcmResampler(44_100, 1)
        val b = ShortArrayBuilder()
        var i = 0
        while (i < input.size) {
            val n = minOf(1000, input.size - i)
            b.addAll(r.feed(input.copyOfRange(i, i + n)))
            i += n
        }
        assertArrayEquals(whole, b.toArray())
        assertEquals(16_000, whole.size)
    }
}

class PcmRingTest {
    @Test
    fun itReadsBackWhatWasWritten() {
        val ring = PcmRing(1000)
        ring.append(ramp(0, 300))
        assertArrayEquals(ramp(100, 50), ring.read(100, 150))
        assertEquals(300L, ring.written)
    }

    @Test
    fun theOldestSamplesAreDroppedWhenItWraps() {
        val ring = PcmRing(1000)
        ring.append(ramp(0, 700))
        ring.append(ramp(700, 700))
        assertEquals(1400L, ring.written)
        assertEquals(400L, ring.firstAvailable())
        assertArrayEquals(ramp(400, 10), ring.read(0, 410))
        assertArrayEquals(ramp(1390, 10), ring.read(1390, 1500))
    }

    @Test
    fun aWriteLongerThanTheRingKeepsTheTail() {
        val ring = PcmRing(100)
        ring.append(ramp(0, 250))
        assertEquals(250L, ring.written)
        assertArrayEquals(ramp(150, 100), ring.read(0, 250))
    }

    @Test
    fun clearLeavesAGapAndChangesTheEpoch() {
        val ring = PcmRing(1000)
        ring.append(ramp(0, 300))
        val e = ring.epoch
        ring.clear()
        assertTrue(ring.isEmpty())
        assertTrue(ring.epoch != e)
        assertEquals(0, ring.read(0, 300).size)
        ring.append(ramp(300, 10))
        assertArrayEquals(ramp(300, 10), ring.read(0, 400))
    }

    @Test
    fun theClearHookRunsBeforeTheDataIsGone() {
        val ring = PcmRing(1000)
        ring.append(ramp(0, 50))
        var seen = -1
        ring.beforeClear = { seen = ring.read(0, 50).size }
        ring.clear()
        assertEquals(50, seen)
    }

    @Test
    fun aSampleIsFoundFromTheMediaTimeOfItsBuffer() {
        val ring = PcmRing(10_000)
        // Two buffers of 100 ms each: media time 5.0 s and 5.1 s.
        ring.anchor(5_000_000)
        ring.append(ramp(0, 1600))
        ring.anchor(5_100_000)
        ring.append(ramp(1600, 1600))
        assertEquals(0L, ring.sampleFor(5_000_000))
        assertEquals(1600L, ring.sampleFor(5_100_000))
        assertEquals(2400L, ring.sampleFor(5_150_000))
        // Before the first anchor: extrapolated backwards.
        assertEquals(-800L, ring.sampleFor(4_950_000))
    }

    @Test
    fun noAnchorMeansNoMapping() {
        assertNull(PcmRing(100).sampleFor(1_000_000))
    }

    @Test
    fun aDiscontinuityInMediaTimeKeepsEachSideRight() {
        val ring = PcmRing(10_000)
        ring.anchor(0)
        ring.append(ramp(0, 1600))
        // The next buffer jumps to 60 s (a skipped region inside one stream).
        ring.anchor(60_000_000)
        ring.append(ramp(1600, 1600))
        assertEquals(800L, ring.sampleFor(50_000))
        assertEquals(1600L + 800L, ring.sampleFor(60_050_000))
    }
}

class HeardClockTest {
    @Test
    fun nothingIsKnownUntilTheSinkReports() {
        assertNull(HeardClock().now(1000, true, 1f))
    }

    @Test
    fun whilePlayingItAdvancesAtWallClockTimesSpeed() {
        val c = HeardClock()
        c.note(10_000_000, 5_000)
        assertEquals(10_500_000L, c.now(5_500, true, 1f))
        assertEquals(11_000_000L, c.now(5_500, true, 2f))
    }

    @Test
    fun whilePausedItStandsStill() {
        val c = HeardClock()
        c.note(10_000_000, 5_000)
        assertEquals(10_000_000L, c.now(9_000, false, 1f))
    }

    @Test
    fun resetForgets() {
        val c = HeardClock()
        c.note(1, 1)
        c.reset()
        assertNull(c.now(2, true, 1f))
    }
}

class ClipCaptureTest {
    private fun ring(samples: Int): PcmRing {
        val r = PcmRing(10_000)
        r.append(ramp(0, samples))
        return r
    }

    @Test
    fun itCopiesTheWindowAsTheAfterPartArrives() {
        val ring = ring(500)
        val c = ClipCapture("u", 100, 300, 700, ring.epoch, 0.0)
        c.update(ring, true)
        assertFalse(c.finished)
        ring.append(ramp(500, 400))
        c.update(ring, true)
        assertEquals("complete", c.reason)
        assertArrayEquals(ramp(100, 600), c.samples())
    }

    @Test
    fun aPauseAfterThePressEndsItEarlyWithWhatItHas() {
        val ring = ring(500)
        val c = ClipCapture("u", 100, 300, 700, ring.epoch, 0.0)
        c.update(ring, false)
        assertEquals("paused", c.reason)
        assertArrayEquals(ramp(100, 400), c.samples())
    }

    @Test
    fun aSeekEndsItAndKeepsWhatWasCopied() {
        val ring = ring(500)
        val c = ClipCapture("u", 100, 300, 700, ring.epoch, 0.0)
        c.update(ring, true)
        ring.clear()
        ring.append(ramp(9000, 400))
        c.update(ring, true)
        assertEquals("seek", c.reason)
        assertArrayEquals(ramp(100, 400), c.samples())
    }

    @Test
    fun aRingThatDroppedUnreadSamplesEndsItAsAGap() {
        val ring = PcmRing(1000)
        ring.append(ramp(0, 500))
        val c = ClipCapture("u", 100, 300, 5000, ring.epoch, 0.0)
        ring.append(ramp(500, 2000))
        c.update(ring, true)
        assertEquals("gap", c.reason)
    }

    @Test
    fun theLeadInItHasIsReported() {
        val ring = ring(500)
        val c = ClipCapture("u", 100, 100L + 3 * CLIP_RATE, 100L + 5 * CLIP_RATE, ring.epoch, 90.0)
        assertEquals(0.0, c.haveBeforeSeconds, 0.0)
    }

    @Test
    fun theLongestWindowsStillFitBecauseSamplesAreCopiedOutAsTheyCome() {
        // 180 s before and 180 s after is more than one ring (180 s) holds at the end.
        val ring = PcmRing()
        val total = 360 * CLIP_RATE
        val press = 180L * CLIP_RATE
        ring.append(ShortArray(press.toInt()) { 1 })
        val c = ClipCapture("u", 0, press, press + 180L * CLIP_RATE, ring.epoch, 180.0)
        c.update(ring, true)
        var written = press.toInt()
        while (written < total) {
            ring.append(ShortArray(CLIP_RATE / 2) { 2 })
            written += CLIP_RATE / 2
            c.update(ring, true)
        }
        assertEquals("complete", c.reason)
        assertEquals(total, c.samples().size)
    }
}

class ClipRecorderTest {
    private class Collect : ClipSink {
        val clips = ArrayList<FinishedClip>()
        override fun finished(clip: FinishedClip) {
            clips.add(clip)
        }
    }

    private val ring = PcmRing(WindowMath.RING_SECONDS * CLIP_RATE)
    private val heard = HeardClock()
    private val sink = Collect()
    private var now = 0L
    private val recorder = ClipRecorder(ring, heard, sink) { now }

    /// 10 s of audio whose sample value is its own index / 16, written as 100 ms buffers from media time [startUs].
    private fun play(seconds: Int, startUs: Long) {
        for (i in 0 until seconds * 10) {
            ring.anchor(startUs + i * 100_000L)
            val base = (ring.written).toInt()
            ring.append(ShortArray(1600) { ((base + it) / 16).toShort() })
        }
    }

    @Test
    fun theSinkPositionPicksTheRingSampleNotTheWallClock() {
        // 20 s of audio at media time 100 s; the sink says 15 s have been heard, though the tap is 20 s in.
        play(20, 100_000_000)
        heard.note(115_000_000, 1000)
        now = 1000
        assertTrue(recorder.begin("u", 10, 10, 115.0, false, 1f))
        // Paused at the press: it finishes at once with the lead-in and what the sink had been handed after it.
        assertEquals(1, sink.clips.size)
        val c = sink.clips[0]
        assertEquals("u", c.uuid)
        // Press at 15 s into the ring, 10 s of lead-in, then what the sink had already been handed (to 20 s).
        assertEquals(15 * CLIP_RATE, c.pcm.size)
        assertEquals(10.0, c.haveBeforeSeconds, 0.001)
        // First sample is 5 s in: value index/16.
        assertEquals((5 * CLIP_RATE / 16).toShort(), c.pcm[0])
    }

    @Test
    fun speedMovesTheHeardPositionFasterThanTheWallClock() {
        play(30, 0)
        heard.note(10_000_000, 0)
        now = 2000 // 2 s of wall clock at 1.5x = 3 s of book
        recorder.begin("u", 5, 5, 13.0, true, 1.5f)
        recorder.poll(false)
        val c = sink.clips.single()
        // Press at 13 s, so the clip starts at 8 s.
        assertEquals((8 * CLIP_RATE / 16).toShort(), c.pcm[0])
    }

    @Test
    fun aPlayingPressKeepsCapturingUntilTheAfterWindowIsIn() {
        play(20, 0)
        heard.note(10_000_000, 0)
        recorder.begin("u", 5, 15, 10.0, true, 1f)
        assertTrue(recorder.isCapturing("u"))
        assertEquals(0, sink.clips.size)
        play(6, 20_000_000)
        recorder.poll(true)
        assertFalse(recorder.isCapturing("u"))
        val c = sink.clips.single()
        assertEquals("complete", c.reason)
        assertEquals(20 * CLIP_RATE, c.pcm.size)
    }

    @Test
    fun aSeekDuringTheAfterWindowDeliversWhatWasHeardBeforeIt() {
        play(20, 0)
        heard.note(10_000_000, 0)
        recorder.begin("u", 5, 20, 10.0, true, 1f)
        play(2, 20_000_000)
        ring.clear()
        val c = sink.clips.single()
        assertEquals("seek", c.reason)
        // From 5 s to the end of what was written (22 s).
        assertEquals(17 * CLIP_RATE, c.pcm.size)
        assertFalse(recorder.isCapturing("u"))
    }

    @Test
    fun anEmptyRingMeansTheCallerShouldTryTheFile() {
        assertFalse(recorder.begin("u", 10, 10, 50.0, true, 1f))
        assertEquals(0, sink.clips.size)
    }

    @Test
    fun withoutMediaTimeItAssumesAHalfSecondOfLatency() {
        play(20, 0)
        recorder.begin("u", 5, 5, 19.0, false, 1f)
        val c = sink.clips.single()
        // Press at 20 s - 0.5 s = 19.5 s; start 5 s earlier.
        assertEquals((14.5 * CLIP_RATE / 16).toInt().toShort(), c.pcm[0])
    }

    @Test
    fun aSecondBeginForTheSameRowIsIgnored() {
        play(20, 0)
        heard.note(10_000_000, 0)
        assertTrue(recorder.begin("u", 5, 50, 10.0, true, 1f))
        assertTrue(recorder.begin("u", 5, 50, 10.0, true, 1f))
        recorder.finishAll()
        assertEquals(1, sink.clips.size)
    }

    @Test
    fun finishingAllEndsEveryOpenCapture() {
        play(20, 0)
        heard.note(10_000_000, 0)
        recorder.begin("a", 5, 50, 10.0, true, 1f)
        recorder.begin("b", 5, 50, 10.0, true, 1f)
        recorder.finishAll()
        assertEquals(setOf("a", "b"), sink.clips.map { it.uuid }.toSet())
    }

    @Test
    fun cancelDropsTheCaptureWithoutDelivering() {
        play(20, 0)
        heard.note(10_000_000, 0)
        recorder.begin("a", 5, 50, 10.0, true, 1f)
        recorder.cancel("a")
        recorder.finishAll()
        assertEquals(0, sink.clips.size)
    }
}

class TapAndSinkSettingsTest {
    @Test
    fun floatOutputOffloadAndTunnellingStayOff() {
        // Any of them bypasses the custom processor chain, so the tap would hear nothing.
        assertFalse(TapSinkSettings.FLOAT_OUTPUT)
        assertFalse(TapSinkSettings.OFFLOAD)
        assertFalse(TapSinkSettings.TUNNELLING)
    }

    @Test
    fun theRingIsSizedForTheLongestWindow() {
        assertEquals(180 * 16_000, PcmRing().capacity)
        assertEquals(WindowMath.MAX_SECONDS, WindowMath.RING_SECONDS)
    }
}

class TrackRangesTest {
    @Test
    fun aWindowInsideOneFileIsOneSpan() {
        val spans = TrackRanges.overlap(listOf(0.0, 600.0, 1200.0), listOf(600.0, 600.0, 600.0), 700.0, 760.0)
        assertEquals(1, spans.size)
        assertEquals(1, spans[0].index)
        assertEquals(100_000_000L, spans[0].fromUs)
        assertEquals(160_000_000L, spans[0].toUs)
    }

    @Test
    fun aWindowAcrossAFileBoundaryIsTwoSpans() {
        val spans = TrackRanges.overlap(listOf(0.0, 600.0), listOf(600.0, 600.0), 570.0, 630.0)
        assertEquals(listOf(0, 1), spans.map { it.index })
        assertEquals(570_000_000L, spans[0].fromUs)
        assertEquals(600_000_000L, spans[0].toUs)
        assertEquals(0L, spans[1].fromUs)
        assertEquals(30_000_000L, spans[1].toUs)
    }

    @Test
    fun aWindowOutsideEveryFileIsNothing() {
        assertTrue(TrackRanges.overlap(listOf(0.0), listOf(10.0), 50.0, 60.0).isEmpty())
    }
}

class LanguageTagTest {
    @Test
    fun names_codes_and_blanks() {
        assertEquals("en-US", LanguageTag.of(null))
        assertEquals("en-US", LanguageTag.of(""))
        assertEquals("en-US", LanguageTag.of("English"))
        assertEquals("de-DE", LanguageTag.of("deu"))
        assertEquals("fr-FR", LanguageTag.of("fr"))
        assertEquals("pt-BR", LanguageTag.of("pt_br"))
        assertEquals("en-US", LanguageTag.of("klingon"))
    }
}

class TitleExcerptTest {
    @Test
    fun aShortTextIsKeptWhole() {
        assertEquals("a short line", TitleExcerpt.of("  a  short\nline "))
    }

    @Test
    fun aLongTextIsCutAtAWordNearSixtyCharacters() {
        val t = TitleExcerpt.of("It was the best of times, it was the worst of times, it was the age of wisdom")
        assertTrue(t.endsWith("…"))
        assertTrue(t.length <= 61)
        assertEquals("It was the best of times, it was the worst of times, it was…", t)
    }

    @Test
    fun anUnbrokenRunIsCutAtSixty() {
        val t = TitleExcerpt.of("x".repeat(100))
        assertEquals(61, t.length)
    }
}
