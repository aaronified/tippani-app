package io.github.aaronified.tippani.listen.clips

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BracketTagsTest {
    @Test
    fun aTextThatIsOnlyATagSaysNothing() {
        for (t in listOf("[BLANK_AUDIO]", " [BLANK_AUDIO] ", "(music)", "[ Silence ]", "*sigh*", "♪", "(upbeat music)", "[MUSIC] (applause)", "", "   ")) {
            assertTrue("'$t'", BracketTags.isOnlyTags(t))
            assertEquals("'$t'", "", BracketTags.clean(t))
        }
    }

    @Test
    fun wordsAreKeptEvenWithBracketsInThem() {
        assertEquals("Hello there.", BracketTags.clean("  Hello there. "))
        assertEquals("He left (quietly) at six.", BracketTags.clean("He left (quietly) at six."))
        assertEquals("[BLANK_AUDIO] and then she spoke.", BracketTags.clean("[BLANK_AUDIO] and then she spoke."))
        assertFalse(BracketTags.isOnlyTags("(he said) yes"))
    }
}

class ModelFilesTest {
    @Test
    fun theRolesAreFoundFromTheNames() {
        val f = ModelFiles.find(listOf("tiny.en-encoder.int8.onnx", "tiny.en-decoder.int8.onnx", "tiny.en-tokens.txt", "silero_vad.onnx", "ready.json"))
        assertNotNull(f)
        assertEquals("tiny.en-encoder.int8.onnx", f!!.encoder)
        assertEquals("tiny.en-decoder.int8.onnx", f.decoder)
        assertEquals("tiny.en-tokens.txt", f.tokens)
        assertEquals("silero_vad.onnx", f.vad)
    }

    @Test
    fun aMissingFileOrAPartIsNotAModel() {
        assertNull(ModelFiles.find(listOf("a-encoder.onnx", "a-decoder.onnx", "a-tokens.txt")))
        assertNull(ModelFiles.find(listOf("a-encoder.onnx", "a-decoder.onnx.part", "a-tokens.txt", "silero_vad.onnx")))
    }

    @Test
    fun theTwoVoiceModelsAreFoundWhenTheyAreThereAndAreNotNeeded() {
        val plain = ModelFiles.find(listOf("tiny.en-encoder.int8.onnx", "tiny.en-decoder.int8.onnx", "tiny.en-tokens.txt", "silero_vad.onnx"))!!
        assertNull(plain.segmentation)
        assertNull(plain.speaker)
        assertFalse(plain.canTellVoices)
        val both = ModelFiles.find(
            listOf(
                "tiny.en-encoder.int8.onnx", "tiny.en-decoder.int8.onnx", "tiny.en-tokens.txt", "silero_vad.onnx",
                "pyannote-segmentation-3-0.onnx", "nemo_en_titanet_small.onnx", "3dspeaker_speech_eres2net.onnx.part",
            ),
        )!!
        assertEquals("pyannote-segmentation-3-0.onnx", both.segmentation)
        assertEquals("nemo_en_titanet_small.onnx", both.speaker)
        assertTrue(both.canTellVoices)
        // One of the two is not enough to tell voices apart.
        assertFalse(ModelFiles.find(listOf("a-encoder.onnx", "a-decoder.onnx", "a-tokens.txt", "silero_vad.onnx", "speaker-embedding.onnx"))!!.canTellVoices)
    }

    private val voices = listOf("pyannote-segmentation-3-0.onnx", "wespeaker_en_voxceleb_resnet34.onnx")

    @Test
    fun anEnglishOnlyModelReadsEnglishAndAMultilingualOneReadsTheClipsLanguage() {
        val en = ModelFiles.find(listOf("tiny.en-encoder.int8.onnx", "tiny.en-decoder.int8.onnx", "tiny.en-tokens.txt", "silero_vad.onnx"))!!
        assertEquals("en", en.languageFor("en-US"))
        assertEquals("en", en.languageFor(null))
        assertNull(en.languageFor("de-DE"))
        val multi = ModelFiles.find(listOf("tiny-encoder.int8.onnx", "tiny-decoder.int8.onnx", "tiny-tokens.txt", "silero_vad.onnx"))!!
        assertEquals("de", multi.languageFor("de-DE"))
        assertEquals("bn", multi.languageFor("bn-IN"))
        assertEquals("en", multi.languageFor("en-GB"))
    }

    @Test
    fun aFoldersCapabilitiesComeFromItsIdAndItsFiles() {
        val att = ModelCapabilities.of(
            "whisper-tiny-attention-int8",
            listOf("tiny-encoder.int8.onnx", "tiny-decoder.int8.onnx", "tiny-tokens.txt", "silero_vad.onnx") + voices,
        )!!
        assertTrue(att.wordTimes)
        assertTrue(att.speakers)
        assertTrue(att.multilingual)
        // fetched before the server added the voice pair: sentences only, and the voices are what is missing
        val old = ModelCapabilities.of(
            "whisper-tiny.en-int8",
            listOf("tiny.en-encoder.int8.onnx", "tiny.en-decoder.int8.onnx", "tiny.en-tokens.txt", "silero_vad.onnx", "ready.json"),
        )!!
        assertFalse(old.wordTimes)
        assertFalse(old.speakers)
        assertFalse(old.multilingual)
        // a half-fetched voice file counts for nothing
        val part = ModelCapabilities.of(
            "whisper-tiny.en-int8",
            listOf("tiny.en-encoder.int8.onnx", "tiny.en-decoder.int8.onnx", "tiny.en-tokens.txt", "silero_vad.onnx", voices[0], voices[1] + ".part"),
        )!!
        assertFalse(part.speakers)
        assertNull(ModelCapabilities.of("x", listOf("ready.json")))
    }
}
