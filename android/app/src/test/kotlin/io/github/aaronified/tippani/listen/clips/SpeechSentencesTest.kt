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

class SentenceGrouperTest {
    private fun f(text: String, start: Double, end: Double) = Fragment(text, start, end)

    @Test
    fun piecesAreJoinedUntilOneEndsAFullStop() {
        val s = SentenceGrouper.group(
            listOf(
                f("It is a truth universally acknowledged,", 0.4, 3.1),
                f("that a single man in possession of a good fortune,", 3.6, 7.0),
                f("must be in want of a wife.", 7.5, 10.2),
                f("However little known the feelings.", 11.0, 13.5),
            ),
        )
        assertEquals(2, s.size)
        assertEquals("It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.", s[0].text)
        assertEquals(0.4, s[0].start, 0.0)
        assertEquals(10.2, s[0].end, 0.0)
        assertEquals(11.0, s[1].start, 0.0)
        assertEquals(13.5, s[1].end, 0.0)
    }

    @Test
    fun aQuestionMarkAnExclamationMarkAndQuotesEndASentenceToo() {
        val s = SentenceGrouper.group(
            listOf(f("Who is there?", 0.0, 1.0), f("\"Go away!\"", 2.0, 3.0), f("she said quietly", 3.5, 4.5)),
        )
        assertEquals(listOf("Who is there?", "\"Go away!\"", "she said quietly"), s.map { it.text })
        assertEquals(listOf(0.0, 2.0, 3.5), s.map { it.start })
    }

    @Test
    fun theLastPieceWithNoStopIsStillASentence() {
        val s = SentenceGrouper.group(listOf(f("and then it", 1.0, 2.0), f("went on", 2.5, 3.0)))
        assertEquals(1, s.size)
        assertEquals("and then it went on", s[0].text)
        assertEquals(1.0, s[0].start, 0.0)
        assertEquals(3.0, s[0].end, 0.0)
    }

    @Test
    fun anAbbreviationOrAnInitialDoesNotEndASentence() {
        val s = SentenceGrouper.group(
            listOf(f("Then Mr.", 0.0, 1.0), f("Bennett came in.", 1.2, 2.0), f("Said J.", 3.0, 3.5), f("K. Rowling.", 3.6, 4.5)),
        )
        assertEquals(listOf("Then Mr. Bennett came in.", "Said J. K. Rowling."), s.map { it.text })
        assertEquals(listOf(0.0, 3.0), s.map { it.start })
        assertFalse(SentenceGrouper.endsSentence("with Dr."))
        assertTrue(SentenceGrouper.endsSentence("the end."))
        assertTrue(SentenceGrouper.endsSentence("wait..."))
        assertTrue(SentenceGrouper.endsSentence("Mr. Darcy?"))
        assertTrue("a sentence can end with the word No.", SentenceGrouper.endsSentence("She said no."))
    }

    @Test
    fun tagOnlyPiecesAreLeftOutAndDoNotMoveATime() {
        val s = SentenceGrouper.group(
            listOf(f("[BLANK_AUDIO]", 0.0, 5.0), f("Hello.", 6.0, 7.0), f("(music)", 8.0, 12.0), f("Goodbye.", 13.0, 14.0)),
        )
        assertEquals(listOf("Hello.", "Goodbye."), s.map { it.text })
        assertEquals(listOf(6.0, 13.0), s.map { it.start })
        assertEquals(listOf(7.0, 14.0), s.map { it.end })
    }

    @Test
    fun aTagBetweenTwoHalvesOfASentenceDoesNotSplitIt() {
        val s = SentenceGrouper.group(listOf(f("The long road", 0.0, 1.0), f("[MUSIC]", 1.2, 2.0), f("went on.", 2.5, 3.0)))
        assertEquals(1, s.size)
        assertEquals("The long road went on.", s[0].text)
        assertEquals(3.0, s[0].end, 0.0)
    }

    @Test
    fun nothingInNothingOut() {
        assertTrue(SentenceGrouper.group(emptyList()).isEmpty())
        assertTrue(SentenceGrouper.group(listOf(f("[BLANK_AUDIO]", 0.0, 1.0))).isEmpty())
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
}
