package io.github.aaronified.tippani.listen

import java.util.Calendar
import java.util.Date
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class BookmarkNameTest {
    private val press: Date = Calendar.getInstance().apply {
        clear()
        set(2026, Calendar.NOVEMBER, 8, 4, 5)
    }.time

    private val bengali = "জানুয়ারি|ফেব্রুয়ারি|মার্চ|এপ্রিল|মে|জুন|জুলাই|আগস্ট|সেপ্টেম্বর|অক্টোবর|নভেম্বর|ডিসেম্বর"

    @Test
    fun theMonthIsTheAppsOwn() {
        val said = ListenSettings.fromJson(JSONObject().put("monthNames", bengali))
        assertEquals("8 নভেম্বর 2026, 04:05", said.bookmarkName(press))
        // kept, so a press with the app closed has it too
        assertEquals("8 নভেম্বর 2026, 04:05", ListenSettings.fromJson(said.toJson()).bookmarkName(press))
    }

    @Test
    fun withNoMonthsSaidItIsEnglish() {
        assertEquals("8 November 2026, 04:05", ListenSettings().bookmarkName(press))
        assertEquals("8 November 2026, 04:05", ListenSettings(monthNames = "one|two").bookmarkName(press))
    }
}
