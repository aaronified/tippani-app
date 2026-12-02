package io.github.aaronified.tippani.listen.clips

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SpeechCheckTest {
    @Test
    fun aModelForTheSameLanguageCounts() {
        assertTrue(SpeechCheck.hasModel(listOf("en-GB"), "en-US"))
        assertTrue(SpeechCheck.hasModel(listOf("de-DE", "en-US"), "en-us"))
    }

    @Test
    fun aModelForAnotherLanguageDoesNot() {
        assertFalse(SpeechCheck.hasModel(listOf("de-DE", "fr-FR"), "en-US"))
        assertFalse(SpeechCheck.hasModel(emptyList(), "en-US"))
    }
}
