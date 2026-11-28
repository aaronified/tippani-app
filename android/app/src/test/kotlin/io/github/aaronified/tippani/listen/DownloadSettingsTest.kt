package io.github.aaronified.tippani.listen

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DownloadSettingsTest {
    @Test
    fun theDownloadSettingsHaveTheirDefaults() {
        val s = ListenSettings.fromJson(JSONObject())
        assertTrue(s.wifiOnly)
        assertEquals(5L * 1024 * 1024 * 1024, s.storageCeilingBytes)
        assertFalse(s.deleteAfterFinishing)
    }

    @Test
    fun theyRoundTripAndKeepTheirValuesWhenOnlyOthersChange() {
        val s = ListenSettings(wifiOnly = false, storageCeilingBytes = 123_456_789_012L, deleteAfterFinishing = true)
        val back = ListenSettings.fromJson(s.toJson())
        assertEquals(s, back)
        // What the channel does: start from the stored settings and lay Dart's keys over them.
        val j = back.toJson().put("jumpBackSeconds", 30)
        val merged = ListenSettings.fromJson(j)
        assertEquals(30, merged.jumpBackSeconds)
        assertEquals(123_456_789_012L, merged.storageCeilingBytes)
        assertTrue(merged.deleteAfterFinishing)
    }

    @Test
    fun theDownloadListIsSentAtMostOnceASecondAndTheLastChangeIsNotLost() {
        var now = 10_000L
        val later = ArrayList<Pair<Long, () -> Unit>>()
        var sent = 0
        val t = SendThrottle({ now }, { ms, run -> later.add(ms to run) })
        t.request { sent++ }
        assertEquals(1, sent)
        now += 100
        t.request { sent++ }
        t.request { sent++ }
        assertEquals(1, sent)
        assertEquals(1, later.size)
        assertEquals(900L, later[0].first)
        now += 900
        later[0].second()
        assertEquals(2, sent)
        now += 1500
        t.request { sent++ }
        assertEquals(3, sent)
    }
}
