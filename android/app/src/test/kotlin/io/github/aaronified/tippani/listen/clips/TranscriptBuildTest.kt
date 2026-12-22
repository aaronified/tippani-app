package io.github.aaronified.tippani.listen.clips

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// Words said one after another from [start], each [each] seconds long with [gap] between, as a model that times its
/// words gives them.
private fun said(text: String, start: Double, each: Double = 0.3, gap: Double = 0.05, estimated: Boolean = false): List<TimedWord> {
    var t = start
    return text.split(" ").map { w ->
        TimedWord(w, t, t + each, estimated).also { t += each + gap }
    }
}

private fun chunk(text: String, start: Double, each: Double = 0.3, gap: Double = 0.05) = ChunkWords(said(text, start, each, gap))

class ChunkPackerTest {
    @Test
    fun shortSpeechIsOneChunk() {
        val spans = listOf(Span(0.5, 4.0), Span(4.4, 9.0), Span(10.0, 15.0))
        assertEquals(listOf(spans), ChunkPacker.pack(spans))
    }

    @Test
    fun aLongClipIsCutAtItsLongestPauseNotWhereTheRoomRanOut() {
        // Breaths of 0.3 s all the way, and one real stop of 1.2 s at 20 s.
        val spans = listOf(
            Span(0.0, 5.0), Span(5.3, 10.0), Span(10.3, 15.0), Span(15.3, 20.0),
            Span(21.2, 26.0), Span(26.3, 30.0), Span(30.3, 35.0),
        )
        val chunks = ChunkPacker.pack(spans)
        assertEquals(2, chunks.size)
        // Room ran out after 26.0; the cut is at the stop before 21.2.
        assertEquals(20.0, chunks[0].last().end, 0.0)
        assertEquals(21.2, chunks[1].first().start, 0.0)
        assertTrue(chunks.all { it.last().end - it.first().start <= ChunkPacker.MAX_SECONDS })
        assertEquals(spans, chunks.flatten())
    }

    @Test
    fun aPauseTooEarlyInTheChunkIsNotTaken() {
        // The long stop is at 3 s: cutting there would make a 3 s chunk, so the cut is the best of the later pauses.
        val spans = listOf(Span(0.0, 3.0), Span(5.0, 12.0), Span(12.3, 20.0), Span(20.6, 27.0), Span(27.3, 34.0))
        val chunks = ChunkPacker.pack(spans)
        assertEquals(20.0, chunks[0].last().end, 0.0)
    }

    @Test
    fun nothingInNothingOut() {
        assertTrue(ChunkPacker.pack(emptyList()).isEmpty())
    }
}

class SentenceBuilderTest {
    @Test
    fun aSentenceRunsThroughItsBreathsToTheFullStopTheModelWrote() {
        // One chunk, read whole: the commas have pauses of 0.45 s after them, the detector's old cutting places.
        val words = said("We know that prejudice can undermine the American system of jurisprudence,", 1.0) +
            said("or affect our objectivity,", 5.25) +
            said("sometimes even without our knowing it.", 7.05) +
            said("Others disagree.", 10.5)
        val s = SentenceBuilder.build(listOf(ChunkWords(words)), 30.0)
        assertEquals(
            listOf(
                "We know that prejudice can undermine the American system of jurisprudence, or affect our objectivity, sometimes even without our knowing it.",
                "Others disagree.",
            ),
            s.map { it.text },
        )
        assertEquals(1.0, s[0].start, 0.0)
        assertEquals(words[20].end, s[0].end, 1e-9)
        assertEquals(10.5, s[1].start, 0.0)
        assertEquals(21, s[0].words.size)
        assertEquals("jurisprudence,", s[0].words[10].text)
    }

    @Test
    fun aChunkEdgeWithNoPauseDoesNotEndTheSentenceAndTheModelsFullStopAndCapitalAreTakenBack() {
        // The model ends every chunk with a full stop and starts the next with a capital. The narrator did not stop.
        val a = chunk("It can undermine the American system of jurisprudence.", 1.0)
        val b = ChunkWords(said("Or affect our objectivity.", a.words.last().end + 0.2))
        val c = ChunkWords(said("Sometimes even without our knowing it.", b.words.last().end + 0.3))
        val s = SentenceBuilder.build(listOf(a, b, c), 60.0)
        assertEquals(
            listOf("It can undermine the American system of jurisprudence or affect our objectivity sometimes even without our knowing it."),
            s.map { it.text },
        )
        assertEquals(1.0, s[0].start, 0.0)
        assertEquals(c.words.last().end, s[0].end, 1e-9)
    }

    @Test
    fun aChunkEdgeWithARealPauseKeepsItsFullStop() {
        val a = chunk("The court rose.", 1.0)
        val b = ChunkWords(said("Or so they said.", a.words.last().end + 0.9))
        val s = SentenceBuilder.build(listOf(a, b), 60.0)
        assertEquals(listOf("The court rose.", "Or so they said."), s.map { it.text })
    }

    @Test
    fun aNameAtAChunkEdgeKeepsItsCapitalAndAQuestionKeepsItsMark() {
        val a = chunk("He turned to", 1.0)
        val b = ChunkWords(said("Marlow and waited.", a.words.last().end + 0.1))
        assertEquals(listOf("He turned to Marlow and waited."), SentenceBuilder.build(listOf(a, b), 60.0).map { it.text })
        val q = chunk("Who is there?", 1.0)
        val r = ChunkWords(said("The door stayed shut.", q.words.last().end + 0.1))
        assertEquals(listOf("Who is there?", "The door stayed shut."), SentenceBuilder.build(listOf(q, r), 60.0).map { it.text })
    }

    @Test
    fun aLongPauseEndsASentenceThatHasNoPunctuationButNotAfterAComma() {
        val words = said("others and it must be said", 1.0) + said("some scientists disagree with that,", 5.0) + said("as they would", 9.0)
        val s = SentenceBuilder.build(listOf(ChunkWords(words)), 60.0)
        assertEquals(listOf("others and it must be said", "some scientists disagree with that, as they would"), s.map { it.text })
    }

    @Test
    fun aPauseBetweenEstimatedWordsEndsNothingBecauseNobodyKnowsWhereItIs() {
        val words = said("others and it must be said", 1.0, estimated = true) + said("some scientists disagree", 5.0, estimated = true)
        val s = SentenceBuilder.build(listOf(ChunkWords(words)), 60.0)
        assertEquals(1, s.size)
    }

    @Test
    fun anAbbreviationOrAnInitialDoesNotEndASentence() {
        val s = SentenceBuilder.build(listOf(chunk("Then Mr. Bennett came in. Said J. K. Rowling.", 1.0)), 60.0)
        assertEquals(listOf("Then Mr. Bennett came in.", "Said J. K. Rowling."), s.map { it.text })
        assertFalse(SentenceBuilder.endsSentence("with Dr."))
        assertTrue(SentenceBuilder.endsSentence("the end."))
        assertTrue(SentenceBuilder.endsSentence("wait..."))
        assertTrue(SentenceBuilder.endsSentence("Mr. Darcy?"))
        assertTrue(SentenceBuilder.endsSentence("\"Go away!\""))
        assertTrue("a sentence can end with the word No.", SentenceBuilder.endsSentence("She said no."))
    }

    @Test
    fun theModelsTagsAreNotWords() {
        val s = SentenceBuilder.build(listOf(chunk("[BLANK_AUDIO] The long road [ Silence ] went on. ♪ (he said) Goodbye.", 1.0)), 60.0)
        assertEquals(listOf("The long road went on.", "(he said) Goodbye."), s.map { it.text })
        assertTrue(SentenceBuilder.build(listOf(chunk("[BLANK_AUDIO]", 1.0)), 60.0).isEmpty())
        assertTrue(SentenceBuilder.build(emptyList(), 60.0).isEmpty())
    }

    @Test
    fun aSentenceTheClipCutIntoSaysSo() {
        // Speech from the clip's first moment, and still going at its last.
        val words = said("or affect our objectivity. That was the judge's view. And the jury", 0.05)
        val clip = words.last().end + 0.1
        val s = SentenceBuilder.build(listOf(ChunkWords(words)), clip)
        assertEquals(3, s.size)
        assertTrue(s[0].cutStart)
        assertFalse(s[0].cutEnd)
        assertFalse(s[1].cutStart || s[1].cutEnd)
        assertTrue(s[2].cutEnd)
        // A clip that starts and ends in silence cuts nothing.
        val whole = SentenceBuilder.build(listOf(chunk("The court rose. It was over.", 2.0)), 60.0)
        assertTrue(whole.none { it.cutStart || it.cutEnd })
        // A full stop right at the clip's end may not be the sentence's own.
        val ended = said("The court rose.", 2.0)
        assertTrue(SentenceBuilder.build(listOf(ChunkWords(ended)), ended.last().end + 0.1).single().cutEnd)
    }

    @Test
    fun everySentenceIsItsWords() {
        val s = SentenceBuilder.build(listOf(chunk("One two three. Four five.", 1.0), chunk("Six.", 12.0)), 60.0)
        for (x in s) {
            assertEquals(x.text, x.words.joinToString(" ") { it.text })
            assertEquals(x.start, x.words.first().start, 0.0)
            assertEquals(x.end, x.words.last().end, 0.0)
        }
        assertEquals("One two three. Four five. Six.", SentenceBuilder.text(s))
    }
}

class WordTimesTest {
    @Test
    fun wordsFromTheModelsTokensCarryTheTimesItMeasured() {
        val tokens = listOf(" The", " Amer", "ican", " system", ",", " or", " not", ".", "<|endoftext|>")
        val starts = floatArrayOf(0.2f, 0.5f, 0.8f, 1.1f, 1.5f, 2.4f, 2.7f, 3.0f, 3.0f)
        val w = WordTimes.fromTokens("The American system, or not.", tokens, starts, FloatArray(0), 10.0, listOf(Span(10.1, 11.7), Span(12.3, 13.2)))!!
        assertEquals(listOf("The", "American", "system,", "or", "not."), w.map { it.text })
        assertEquals(listOf(10.2, 10.5, 11.1, 12.4, 12.7), w.map { Math.round(it.start * 10) / 10.0 })
        // A word lasts to the next one, but not across the pause after "system,".
        assertEquals(10.5, w[0].end, 1e-6)
        assertEquals(11.7, w[2].end, 1e-6)
        assertEquals(13.2, w[4].end, 1e-6)
        assertTrue(w.none { it.estimated })
    }

    @Test
    fun aDurationFromTheModelIsTheWordsLength() {
        val w = WordTimes.fromTokens("Call me", listOf(" Call", " me"), floatArrayOf(0.5f, 1.5f), floatArrayOf(0.4f, 0.25f), 0.0, listOf(Span(0.0, 3.0)))!!
        assertEquals(0.9, w[0].end, 1e-6)
        assertEquals(1.75, w[1].end, 1e-6)
    }

    @Test
    fun tokensThatCannotBeTrustedAreRefused() {
        val spans = listOf(Span(0.0, 5.0))
        // No times (a model exported without attention outputs).
        assertNull(WordTimes.fromTokens("Call me", listOf(" Call", " me"), FloatArray(0), FloatArray(0), 0.0, spans))
        // Times that run backwards.
        assertNull(WordTimes.fromTokens("Call me now", listOf(" Call", " me", " now"), floatArrayOf(2f, 1f, 3f), FloatArray(0), 0.0, spans))
        // Times past the end of the chunk.
        assertNull(WordTimes.fromTokens("Call me", listOf(" Call", " me"), floatArrayOf(1f, 40f), FloatArray(0), 0.0, spans))
        // Tokens with no word starts: one long "word" where the text has six.
        assertNull(WordTimes.fromTokens("a b c d e f", listOf("a", "b", "c", "d", "e", "f"), floatArrayOf(0f, 1f, 2f, 3f, 4f, 4.5f), FloatArray(0), 0.0, spans))
    }

    @Test
    fun estimatedWordsFillTheSpeechAndNeverThePauseAndSaySo() {
        val spans = listOf(Span(1.0, 3.0), Span(5.0, 7.0))
        val w = WordTimes.estimate("aaaa bbbb cccc dddd", spans)
        assertEquals(4, w.size)
        assertTrue(w.all { it.estimated })
        assertEquals(1.0, w[0].start, 1e-9)
        assertEquals(2.0, w[0].end, 1e-9)
        assertEquals(3.0, w[1].end, 1e-9)
        assertEquals(5.0, w[2].start, 1e-9)
        assertEquals(7.0, w[3].end, 1e-9)
        // No word lies in the pause from 3 to 5.
        assertTrue(w.none { it.start < 5.0 && it.end > 3.0 + 1e-9 })
        // In order, none before its start.
        for (i in 1 until w.size) assertTrue(w[i].start >= w[i - 1].end - 1e-9)
        // A word that would run over the end of its speech stops there.
        val over = WordTimes.estimate("aaaa bbbbbb cc dddd", spans)
        assertEquals(2.0, over[1].start, 1e-9)
        assertEquals(3.0, over[1].end, 1e-9)
        assertTrue(over[2].start >= 5.0)
        // A longer word gets more of the time.
        val two = WordTimes.estimate("a aaaaaaaaa", listOf(Span(0.0, 10.0)))
        assertEquals(1.0, two[0].end, 1e-9)
    }

    @Test
    fun noSpeechOrNoWordsGivesNoWords() {
        assertTrue(WordTimes.estimate("words", emptyList()).isEmpty())
        assertTrue(WordTimes.estimate("  ", listOf(Span(0.0, 1.0))).isEmpty())
    }

    @Test
    fun aCorrectedSentenceKeepsItsTimesWhenTheWordCountStays() {
        val s = TimedSentence("Call me Ishmail.", 1.0, 2.2, said("Call me Ishmail.", 1.0), speaker = "S1")
        val same = WordTimes.retext(s, "Call me Ishmael.")
        assertEquals("Call me Ishmael.", same.text)
        assertEquals(listOf("Call", "me", "Ishmael."), same.words.map { it.text })
        assertEquals(s.words.map { it.start }, same.words.map { it.start })
        assertTrue(same.words.none { it.estimated })
        // A word more: the times are shared out again inside the sentence, and say they are estimated.
        val more = WordTimes.retext(s, "Do call me Ishmael.")
        assertEquals(4, more.words.size)
        assertTrue(more.words.all { it.estimated })
        assertEquals(1.0, more.words.first().start, 1e-9)
        assertEquals(2.2, more.words.last().end, 1e-9)
        assertEquals("S1", more.speaker)
        // A sentence from before words were kept has none to change.
        assertTrue(WordTimes.retext(TimedSentence("One.", 0.0, 1.0), "Won.").words.isEmpty())
    }
}

class SpeakersTest {
    private val two = SentenceBuilder.build(listOf(chunk("I was there. So was I.", 1.0)), 60.0)

    @Test
    fun noTurnsNoSpeakers() {
        val s = Speakers.assign(two, emptyList())
        assertTrue(s.all { it.speaker == null && it.words.all { w -> w.speaker == null } })
    }

    @Test
    fun voicesAreNumberedInTheOrderTheyFirstSpeak() {
        val split = two[1].start - 0.02
        // The model called the first voice 4 and the second 0.
        val s = Speakers.assign(two, listOf(SpeakerTurn(split, 9.0, 0), SpeakerTurn(0.5, split, 4)))
        assertEquals(listOf("S1", "S2"), s.map { it.speaker })
        assertTrue(s[0].words.all { it.speaker == "S1" })
        assertTrue(s[1].words.all { it.speaker == "S2" })
        assertEquals(two.map { it.text }, s.map { it.text })
    }

    @Test
    fun aSentenceIsGivenTheVoiceThatSaysMostOfItAndEachWordItsOwn() {
        val one = SentenceBuilder.build(listOf(chunk("Stop said the captain quietly.", 1.0)), 60.0)
        val after = one[0].words[1].start - 0.02
        val s = Speakers.assign(one, listOf(SpeakerTurn(0.0, after, 0), SpeakerTurn(after, 9.0, 1))).single()
        assertEquals(listOf("S1", "S2", "S2", "S2", "S2"), s.words.map { it.speaker })
        assertEquals("S2", s.speaker)
    }

    @Test
    fun aWordNoTurnCoversHasNoSpeaker() {
        val s = Speakers.assign(two, listOf(SpeakerTurn(0.0, two[0].end + 0.01, 0)))
        assertEquals("S1", s[0].speaker)
        assertNull(s[1].speaker)
        assertTrue(s[1].words.all { it.speaker == null })
    }

    @Test
    fun aNameIsKeptByTheVoicesIdAndAnEmptyOneTakesItAway() {
        val named = SpeakerNames.with(emptyMap(), "S1", "  Ishmael ")
        assertEquals(mapOf("S1" to "Ishmael"), named)
        assertEquals(mapOf("S1" to "Ishmael", "S2" to "Ahab"), SpeakerNames.with(named, "S2", "Ahab"))
        assertTrue(SpeakerNames.with(named, "S1", " ").isEmpty())
        assertTrue(SpeakerNames.with(named, "S1", null).isEmpty())
    }
}

class PlainTranscriptTest {
    /// A second of tone, then silence, as 16 kHz samples.
    private fun pcm(vararg loud: Pair<Double, Double>, seconds: Double): ShortArray {
        val out = ShortArray((seconds * CLIP_RATE).toInt())
        for ((a, b) in loud) {
            for (i in (a * CLIP_RATE).toInt() until (b * CLIP_RATE).toInt()) out[i] = (8000 * Math.sin(i * 0.2)).toInt().toShort()
        }
        return out
    }

    @Test
    fun theLoudStretchesOfAClipAreFoundAndAShortGapIsNotAPause() {
        val spans = LoudSpans.of(pcm(1.0 to 3.0, 3.1 to 4.0, 6.0 to 8.0, seconds = 10.0))
        assertEquals(2, spans.size)
        assertEquals(1.0, spans[0].start, 0.03)
        assertEquals(4.0, spans[0].end, 0.03)
        assertEquals(6.0, spans[1].start, 0.03)
        assertEquals(8.0, spans[1].end, 0.03)
        assertTrue(LoudSpans.of(ShortArray(CLIP_RATE * 3)).isEmpty())
        assertTrue(LoudSpans.of(ShortArray(0)).isEmpty())
    }

    @Test
    fun anEngineThatGivesOnlyTextGetsSentencesByItsPunctuationAndEstimatedWordsAndNoSpeaker() {
        val t = PlainTranscript.of("Call me Ishmael. Some years ago, never mind how long.", listOf(Span(1.0, 4.0), Span(5.0, 9.0)), 12.0)
        assertEquals("Call me Ishmael. Some years ago, never mind how long.", t.text)
        assertEquals(listOf("Call me Ishmael.", "Some years ago, never mind how long."), t.sentences.map { it.text })
        val words = t.sentences.flatMap { it.words }
        assertEquals(10, words.size)
        assertTrue(words.all { it.estimated && it.speaker == null })
        assertTrue(t.sentences.all { it.speaker == null })
        assertEquals(1.0, words.first().start, 1e-9)
        assertEquals(9.0, words.last().end, 1e-9)
    }

    @Test
    fun textWithNoSoundToPlaceItInKeepsItsWordsAndHasNoTimes() {
        val t = PlainTranscript.of("Call me Ishmael.", emptyList(), 12.0)
        assertEquals("Call me Ishmael.", t.text)
        assertTrue(t.sentences.isEmpty())
        assertNotNull(PlainTranscript.of("[BLANK_AUDIO]", listOf(Span(0.0, 1.0)), 2.0))
        assertEquals("", PlainTranscript.of("[BLANK_AUDIO]", listOf(Span(0.0, 1.0)), 2.0).text)
    }
}
