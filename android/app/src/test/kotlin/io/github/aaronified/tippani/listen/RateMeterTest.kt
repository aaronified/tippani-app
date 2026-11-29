package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class RateMeterTest {
    @Test
    fun aSteadyStreamReadsAsItsRate() {
        val m = RateMeter()
        // 1 MiB every 100 ms for three seconds: 10 MiB a second
        for (i in 1..30) m.add(1024 * 1024, 10_000L + i * 100L)
        val bps = m.perSecond(13_000L)
        val mib = bps / (1024.0 * 1024.0)
        assertTrue("read $mib MiB/s", mib in 9.0..11.0)
    }

    @Test
    fun theFirstChunkIsNotReadAsABurst() {
        val m = RateMeter()
        m.add(64 * 1024, 5_000L)
        // one chunk, read straight away, counts over a second, not over zero time
        assertEquals(64L * 1024, m.perSecond(5_000L))
    }

    @Test
    fun aStalledDownloadFallsToZero() {
        val m = RateMeter()
        for (i in 1..20) m.add(100_000, 1_000L + i * 50L)
        assertTrue(m.perSecond(2_100L) > 0)
        assertEquals(0L, m.perSecond(2_100L + 5_000L))
    }

    @Test
    fun theWindowKeepsOnlyTheLastSeconds() {
        val m = RateMeter(windowMs = 4000)
        // fast for the first ten seconds, then slow: the reading follows the slow part
        for (i in 1..100) m.add(1_000_000, i * 100L)
        for (i in 1..50) m.add(10_000, 10_000L + i * 100L)
        val bps = m.perSecond(15_000L)
        assertTrue("read $bps B/s", bps in 90_000L..110_000L)
    }

    @Test
    fun resetForgetsEverything() {
        val m = RateMeter()
        m.add(500_000, 1_000L)
        m.reset()
        assertEquals(0L, m.perSecond(1_200L))
    }
}
