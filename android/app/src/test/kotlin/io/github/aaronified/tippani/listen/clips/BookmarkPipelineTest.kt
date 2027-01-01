package io.github.aaronified.tippani.listen.clips

import io.github.aaronified.tippani.listen.AbsError
import io.github.aaronified.tippani.listen.AbsFailure
import io.github.aaronified.tippani.listen.BookmarkQueue
import io.github.aaronified.tippani.listen.ListenSettings
import io.github.aaronified.tippani.listen.MapKeyValue
import io.github.aaronified.tippani.listen.PendingBookmark
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/// Audiobookshelf as the pipeline sees it: bookmarks keyed by (item, time), upserted. Survives a "kill".
private class FakeAbs {
    val bookmarks = LinkedHashMap<String, String>()
    var online = true
    var creates = 0
    var titles = 0

    private fun key(item: String, time: Int) = "$item:$time"

    suspend fun create(item: String, time: Int, title: String) {
        if (!online) throw AbsError(AbsFailure.NETWORK)
        creates++
        bookmarks[key(item, time)] = title
    }

    suspend fun retitle(item: String, time: Int, title: String) {
        if (!online) throw AbsError(AbsFailure.NETWORK)
        titles++
        if (key(item, time) !in bookmarks) fail("title sent for a bookmark the server does not have")
        bookmarks[key(item, time)] = title
    }
}

private class FakeGates(var battery: Int = 80, var playing: Boolean = false, var thermal: Boolean = true) : Gates {
    override fun batteryPercent() = battery
    override fun playing() = playing
    override fun thermalOk() = thermal
}

private class FakeTranscriber(var text: String? = "Call me Ishmael. Some years ago, never mind how long precisely, having little money") : Transcriber {
    var calls = 0
    var isAvailable = true
    var onCall: () -> Unit = {}
    var failWith: String? = null
    var closed = 0
    override var lastError: String? = null
    override fun available() = isAvailable
    override fun close() {
        closed++
    }
    override suspend fun transcribe(clip: File, language: String?): String? {
        calls++
        onCall()
        if (text == null) lastError = failWith ?: "unsupported"
        return text
    }
}

class BookmarkStoreTest {
    private val meta = ItemMeta("978-1", "B00X", "English")

    private fun press(s: BookmarkStore, pos: Double, item: String = "li-1", now: Long = 1L) =
        s.press(item, "Moby-Dick", "H. Melville", meta, pos, "Chapter 1", now)

    @Test
    fun aPressWritesTheRowWithEverythingKnown() {
        val s = BookmarkStore(MapKeyValue()) { "u-1" }
        val (row, isNew) = press(s, 12.75)
        assertTrue(isNew)
        assertEquals("u-1", row.uuid)
        assertEquals(BookmarkState.PENDING, row.state)
        assertEquals(12, row.time)
        assertEquals("978-1", row.isbn)
        assertEquals("Chapter 1", row.chapterTitle)
        assertFalse(row.absSynced)
        assertNull(row.clipPath)
    }

    @Test
    fun twoPressesWithinASecondShareOneRowAndMoreThanASecondApartAreTwo() {
        var n = 0
        val s = BookmarkStore(MapKeyValue()) { "u-${++n}" }
        val a = press(s, 100.0)
        val b = press(s, 100.9)
        assertFalse(b.second)
        assertEquals(a.first.uuid, b.first.uuid)
        val c = press(s, 101.5)
        assertTrue(c.second)
        assertNotEquals(a.first.uuid, c.first.uuid)
        assertEquals(2, s.all().size)
        // Another book at the same time is its own row.
        assertTrue(press(s, 100.0, item = "li-2").second)
        assertEquals(3, s.all().size)
    }

    @Test
    fun addIsIdempotentByUuid() {
        val s = BookmarkStore(MapKeyValue())
        val row = BookmarkRow("u", "i", "t", "a", positionSeconds = 1.0, createdAt = 1)
        s.add(row)
        s.add(row.copy(bookTitle = "changed"))
        assertEquals(1, s.all().size)
        assertEquals("t", s.get("u")!!.bookTitle)
    }

    @Test
    fun rowsSurviveARebuildWithEveryFieldIntact() {
        val kv = MapKeyValue()
        val s = BookmarkStore(kv) { "u" }
        press(s, 5.5)
        s.update("u") {
            it.copy(
                state = BookmarkState.TRANSCRIBED, clipPath = "/x/u.m4a", transcript = "words", transcribeError = "e",
                absSynced = true, titleSent = true, clipStart = 4010.5, clipSeconds = 120.0,
                sentences = listOf(
                    TimedSentence(
                        "One two.", 0.5, 3.0,
                        words = listOf(TimedWord("One", 0.5, 1.0, speaker = "S1"), TimedWord("two.", 1.25, 3.0, estimated = true)),
                        speaker = "S1", cutStart = true,
                    ),
                    TimedSentence("Two.", 3.0, 9.25, cutEnd = true),
                ),
                speakerNames = mapOf("S1" to "Ishmael"),
                portionStart = 4014.0, portionEnd = 4020.5,
            )
        }
        val again = BookmarkStore(kv).get("u")!!
        assertEquals(s.get("u"), again)
    }

    @Test
    fun aRowSavedBeforeWordsWereKeptStillReadsAndSavesAsItWas() {
        val kv = MapKeyValue()
        // What 0.25 wrote: sentences with text and times, nothing else.
        kv.put(
            "bookmarks.rows",
            """[{"uuid":"u","itemId":"i","positionSeconds":5.0,"state":"transcribed","transcript":"One. Two.",
               "sentences":[{"text":"One.","start":0.5,"end":3.0},{"text":"Two.","start":3.0,"end":9.0}]}]""",
        )
        val s = BookmarkStore(kv)
        val row = s.get("u")!!
        assertEquals(listOf("One.", "Two."), row.sentences.map { it.text })
        assertEquals(9.0, row.sentences[1].end, 0.0)
        assertTrue(row.sentences.all { it.words.isEmpty() && it.speaker == null && !it.cutStart && !it.cutEnd })
        assertTrue(row.speakerNames.isEmpty())
        // What Dart is handed for it: every sentence has the new keys, empty.
        @Suppress("UNCHECKED_CAST")
        val sent = (s.snapshot().single()["sentences"] as List<Map<String, Any?>>)
        assertEquals(emptyList<Any>(), sent[0]["words"])
        assertNull(sent[0]["speaker"])
        // Saved again, a sentence with nothing new carries no new key.
        s.update("u") { it.copy(absSynced = true) }
        val saved = org.json.JSONArray(kv.get("bookmarks.rows")).getJSONObject(0).getJSONArray("sentences").getJSONObject(0)
        assertEquals(setOf("text", "start", "end"), saved.keys().asSequence().toSet())
    }

    @Test
    fun theMapHandsDartEveryWordWithItsTimesAndItsSpeaker() {
        val s = BookmarkStore(MapKeyValue()) { "u" }
        press(s, 5.0)
        s.update("u") {
            it.copy(
                sentences = listOf(
                    TimedSentence(
                        "Call me", 1.0, 2.0,
                        words = listOf(TimedWord("Call", 1.0, 1.4, speaker = "S2"), TimedWord("me", 1.5, 2.0, estimated = true)),
                        speaker = "S2", cutEnd = true,
                    ),
                ),
                speakerNames = mapOf("S2" to "Ishmael"),
            )
        }
        val m = s.snapshot().single()
        assertEquals(mapOf("S2" to "Ishmael"), m["speakerNames"])
        @Suppress("UNCHECKED_CAST")
        val sentence = (m["sentences"] as List<Map<String, Any?>>).single()
        assertEquals("S2", sentence["speaker"])
        assertEquals(false, sentence["cutStart"])
        assertEquals(true, sentence["cutEnd"])
        assertEquals(
            listOf(
                mapOf("text" to "Call", "start" to 1.0, "end" to 1.4, "estimated" to false, "speaker" to "S2"),
                mapOf("text" to "me", "start" to 1.5, "end" to 2.0, "estimated" to true, "speaker" to null),
            ),
            sentence["words"],
        )
    }

    @Test
    fun aDamagedStoreIsEmptyNotACrash() {
        val kv = MapKeyValue()
        kv.put("bookmarks.rows", "not json")
        assertTrue(BookmarkStore(kv).all().isEmpty())
    }

    @Test
    fun theListenerHearsEveryChangeAndNoNonChange() {
        val s = BookmarkStore(MapKeyValue()) { "u" }
        var heard = 0
        s.listener = { heard++ }
        press(s, 1.0)
        s.update("u") { it.copy(state = BookmarkState.CLIPPED) }
        s.update("u") { it }
        s.markAbsSynced("li-1", 1)
        s.markAbsSynced("li-1", 1)
        s.remove("u")
        assertEquals(4, heard)
    }

    @Test
    fun theMapIsWhatDartReads() {
        val s = BookmarkStore(MapKeyValue()) { "u" }
        press(s, 61.25, now = 99)
        val m = s.snapshot().single()
        assertEquals(
            setOf(
                "uuid", "itemId", "bookTitle", "author", "isbn", "asin", "language", "positionSeconds", "chapterTitle", "createdAt",
                "state", "transcript", "hasClip", "transcribeError", "absSynced",
                "clipStartSeconds", "clipSeconds", "sentences", "speakerNames", "portionStart", "portionEnd",
            ),
            m.keys,
        )
        assertEquals(61.25, m["positionSeconds"])
        assertEquals("pending", m["state"])
        assertEquals(false, m["hasClip"])
        assertEquals(99L, m["createdAt"])
    }

    @Test
    fun theStateFilterSelects() {
        var n = 0
        val s = BookmarkStore(MapKeyValue()) { "u-${++n}" }
        press(s, 1.0)
        press(s, 50.0)
        s.update("u-2") { it.copy(state = BookmarkState.CLIPPED) }
        assertEquals(listOf("u-2"), s.snapshot(BookmarkState.CLIPPED).map { it["uuid"] })
        assertEquals(2, s.snapshot(null).size)
    }

    @Test
    fun itemMetaIsKeptPerItem() {
        val kv = MapKeyValue()
        ItemMetaStore(kv).put("a", ItemMeta("1", "2", "fr"))
        ItemMetaStore(kv).put("b", ItemMeta("", "", ""))
        assertEquals(ItemMeta("1", "2", "fr"), ItemMetaStore(kv).get("a"))
        assertEquals(ItemMeta(), ItemMetaStore(kv).get("b"))
    }
}

class SettingsTest {
    @Test
    fun theClipSettingsHaveTheirDefaults() {
        val s = ListenSettings()
        assertEquals(90, s.bookmarkWindowBeforeSeconds)
        assertEquals(30, s.bookmarkWindowAfterSeconds)
        assertFalse(s.allowOnlineSpeech)
        assertEquals(15, s.minBatteryPercent)
    }

    @Test
    fun theyAreClampedWhenRead() {
        val s = ListenSettings.fromJson(
            JSONObject().put("bookmarkWindowBeforeSeconds", 3).put("bookmarkWindowAfterSeconds", 999)
                .put("minBatteryPercent", 2).put("allowOnlineSpeech", true),
        )
        assertEquals(10, s.bookmarkWindowBeforeSeconds)
        assertEquals(180, s.bookmarkWindowAfterSeconds)
        assertEquals(10, s.minBatteryPercent)
        assertTrue(s.allowOnlineSpeech)
    }

    @Test
    fun theyRoundTripAndMergeLikeTheOtherSettings() {
        val stored = ListenSettings(bookmarkWindowBeforeSeconds = 60, minBatteryPercent = 25)
        val j = stored.toJson()
        // Dart sends only one key: the rest keep their stored value.
        j.put("bookmarkWindowAfterSeconds", 45)
        val merged = ListenSettings.fromJson(j)
        assertEquals(60, merged.bookmarkWindowBeforeSeconds)
        assertEquals(45, merged.bookmarkWindowAfterSeconds)
        assertEquals(25, merged.minBatteryPercent)
    }
}

class SpeechChoiceTest {
    @Test
    fun onDeviceAlwaysRunsOnlineOnlyWhenAllowed() {
        assertTrue(SpeechChoice.mayRun(SpeechAvailability.ONDEVICE, false))
        assertFalse(SpeechChoice.mayRun(SpeechAvailability.ONLINE_ONLY, false))
        assertTrue(SpeechChoice.mayRun(SpeechAvailability.ONLINE_ONLY, true))
        assertFalse(SpeechChoice.mayRun(SpeechAvailability.NONE, true))
    }

    @Test
    fun aMissingLanguageModelIsRetriedOnlineOnlyWhenAllowedAndPossible() {
        val on = SpeechAvailability.ONDEVICE
        assertTrue(SpeechChoice.retryOnline("language", on, true, true))
        assertFalse(SpeechChoice.retryOnline("language", on, false, true))
        assertFalse(SpeechChoice.retryOnline("language", on, true, false))
        assertFalse(SpeechChoice.retryOnline("no_speech", on, true, true))
        assertFalse(SpeechChoice.retryOnline("language", SpeechAvailability.ONLINE_ONLY, true, true))
        assertFalse(SpeechChoice.retryOnline(null, on, true, true))
    }

    @Test
    fun theCodesAreWhatDartIsTold() {
        assertEquals(listOf("ondevice", "online_only", "none"), SpeechAvailability.values().map { it.code })
    }

    @Test
    fun theChainUsesTheFirstEngineThatCanRun() = runBlocking {
        val first = FakeTranscriber("one").also { it.isAvailable = false }
        val second = FakeTranscriber("two")
        val chain = TranscriberChain(listOf(first, second))
        assertTrue(chain.available())
        assertEquals("two", chain.transcribe(File("x")))
        assertEquals(0, first.calls)
        assertFalse(TranscriberChain(listOf(first)).available())
    }

    @Test
    fun anEngineThatFailsHandsTheClipToTheNext() = runBlocking {
        val own = FakeTranscriber(null).also { it.failWith = "language" }
        val phone = FakeTranscriber("from the phone")
        val chain = TranscriberChain(listOf(own, phone))
        assertEquals("from the phone", chain.transcribe(File("x")))
        assertEquals(1, own.calls)
        assertEquals(1, phone.calls)
    }

    @Test
    fun anEngineThatHearsNothingEndsTheChain() = runBlocking {
        val own = FakeTranscriber("")
        val phone = FakeTranscriber("from the phone")
        val chain = TranscriberChain(listOf(own, phone))
        assertEquals("", chain.transcribe(File("x")))
        assertEquals(0, phone.calls)
    }

    @Test
    fun whenEveryEngineFailsTheLastOnesReasonIsTheChainsReason() = runBlocking {
        val own = FakeTranscriber(null).also { it.failWith = "model_load" }
        val phone = FakeTranscriber(null).also { it.failWith = "no_speech" }
        val chain = TranscriberChain(listOf(own, phone))
        assertNull(chain.transcribe(File("x")))
        assertEquals("no_speech", chain.lastError)
        phone.isAvailable = false
        assertNull(chain.transcribe(File("x")))
        assertEquals("model_load", chain.lastError)
    }

    @Test
    fun theTimedAnswerOfAnEngineWithNoTimesHasNoSentences() = runBlocking {
        val t = TranscriberChain(listOf(FakeTranscriber("words"))).transcribeTimed(File("x"), null)!!
        assertEquals("words", t.text)
        assertTrue(t.sentences.isEmpty())
    }

    @Test
    fun theChainClosesEveryEngine() {
        val a = FakeTranscriber()
        val b = FakeTranscriber()
        TranscriberChain(listOf(a, b)).close()
        assertEquals(1, a.closed)
        assertEquals(1, b.closed)
    }
}

class TranscriptionRunnerTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val rowsKv = MapKeyValue()
    private val queueKv = MapKeyValue()
    private val abs = FakeAbs()
    private val gates = FakeGates()
    private val transcriber = FakeTranscriber()
    private var minBattery = 15
    private var capturingNow = emptySet<String>()
    private var makeClipWorks = false
    private var finishedCalls = 0

    private class TimedFake : Transcriber {
        override val lastError: String? = null
        override fun available() = true
        override suspend fun transcribe(clip: File, language: String?): String? = "One. Two."
        override suspend fun transcribeTimed(clip: File, language: String?): Transcript? =
            Transcript("One. Two.", listOf(TimedSentence("One.", 0.5, 3.0), TimedSentence("Two.", 3.0, 9.0)))
    }

    private fun rows() = BookmarkStore(rowsKv) { "u-1" }

    private fun runner(rows: BookmarkStore = rows()) = TranscriptionRunner(
        rows = rows, gates = gates, transcriber = transcriber, minBattery = { minBattery },
        makeClip = { r ->
            if (!makeClipWorks) false else {
                val f = tmp.newFile("made-${r.uuid}.m4a")
                rows.update(r.uuid) { it.copy(clipPath = f.path) }
                true
            }
        },
        capturing = { it in capturingNow },
        sendTitle = { i, t, title -> abs.retitle(i, t, title) },
        flushBookmarks = { BookmarkFlusher(BookmarkQueue(queueKv), rows) { i, t, n -> abs.create(i, t, n) }.flush() },
        onFinished = { finishedCalls++ },
    )

    private fun clipped(s: BookmarkStore, pos: Double = 10.0, synced: Boolean = true): BookmarkRow {
        val f = tmp.newFile()
        val (row, _) = s.press("li-1", "Moby-Dick", "H. Melville", ItemMeta(), pos, "", 1)
        return s.update(row.uuid) {
            it.copy(clipPath = f.path, state = BookmarkState.CLIPPED, absSynced = synced)
        }!!.also { if (synced) abs.bookmarks["li-1:${it.time}"] = "placeholder" }
    }

    @Test
    fun theSentencesWithTheirTimesAreKeptOnTheRow() = runBlocking {
        val s = rows()
        clipped(s)
        TranscriptionRunner(
            rows = s, gates = gates, transcriber = TimedFake(), minBattery = { 15 },
            makeClip = { false }, capturing = { false }, sendTitle = { _, _, _ -> },
        ).run()
        val got = s.get("u-1")!!.sentences
        assertEquals(listOf("One.", "Two."), got.map { it.text })
        assertEquals(3.0, got[1].start, 0.0)
        // and they survive a restart
        assertEquals(got, BookmarkStore(rowsKv).get("u-1")!!.sentences)
    }

    @Test
    fun anEngineWithNoTimesLeavesNoSentences() = runBlocking {
        val s = rows()
        clipped(s)
        runner(s).run()
        assertTrue(s.get("u-1")!!.sentences.isEmpty())
    }

    @Test
    fun aRowWrittenBeforeThePortionScreenReadsBackWithNoClipBoundsAndNoPortion() {
        val old = org.json.JSONObject()
            .put("uuid", "u").put("itemId", "i").put("positionSeconds", 5.0).put("state", "clipped")
        val row = BookmarkRow.fromJson(old)
        assertNull(row.clipStart)
        assertNull(row.portionStart)
        assertTrue(row.sentences.isEmpty())
    }

    @Test
    fun aClippedRowBecomesTranscribedAndTitled() = runBlocking {
        val s = rows()
        clipped(s)
        val r = runner(s).run()
        assertEquals(1, r.done)
        assertEquals(0, r.left)
        assertNull(r.refused)
        val row = s.get("u-1")!!
        assertEquals(BookmarkState.TITLED, row.state)
        assertTrue(row.transcript!!.startsWith("Call me Ishmael"))
        assertTrue(row.titleSent)
        assertEquals("Call me Ishmael. Some years ago, never mind how long…", abs.bookmarks["li-1:10"])
        assertTrue(finishedCalls > 0)
    }

    @Test
    fun wordsCorrectedWhileTheQueueIsSentAreTheTitleSent() = runBlocking {
        val s = rows()
        clipped(s, synced = false)
        var sent: String? = null
        TranscriptionRunner(
            rows = s, gates = gates, transcriber = transcriber, minBattery = { 15 },
            makeClip = { false }, capturing = { false }, sendTitle = { _, _, title -> sent = title },
            // the reader saves an edit while the bookmark is being created on the server
            flushBookmarks = {
                s.setWords("u-1", null, "The corrected words.")
                s.update("u-1") { it.copy(absSynced = true) }
            },
        ).run()
        assertEquals("The corrected words.", sent)
    }

    @Test
    fun belowTheBatteryFloorNothingRunsEvenOnACharger() = runBlocking {
        val s = rows()
        clipped(s)
        gates.battery = 14
        val r = runner(s).run()
        assertEquals("battery", r.refused!!.code)
        assertEquals(0, r.done)
        assertEquals(1, r.left)
        assertEquals(0, transcriber.calls)
        assertEquals(BookmarkState.CLIPPED, s.get("u-1")!!.state)
        gates.battery = 15
        assertEquals(1, runner(s).run().done)
    }

    @Test
    fun theFloorIsTheSettingAndTheDefaultIsFifteen() = runBlocking {
        val s = rows()
        clipped(s)
        minBattery = 30
        gates.battery = 29
        assertEquals("battery", runner(s).run().refused!!.code)
        gates.battery = 30
        assertNull(runner(s).run().refused)
    }

    @Test
    fun nothingRunsWhilePlaybackIsActive() = runBlocking {
        val s = rows()
        clipped(s)
        gates.playing = true
        val r = runner(s).run()
        assertEquals("playing", r.refused!!.code)
        assertEquals(0, transcriber.calls)
    }

    @Test
    fun aHotPhoneIsRefused() = runBlocking {
        val s = rows()
        clipped(s)
        gates.thermal = false
        assertEquals("thermal", runner(s).run().refused!!.code)
        assertEquals(0, transcriber.calls)
    }

    @Test
    fun noEngineIsReportedAndTheClipStays() = runBlocking {
        val s = rows()
        clipped(s)
        transcriber.isAvailable = false
        val r = runner(s).run()
        assertEquals("no_engine", r.refused!!.code)
        assertEquals(1, r.left)
        assertNotNull(s.get("u-1")!!.clipPath)
    }

    @Test
    fun everyGateIsCheckedBeforeEveryClip() = runBlocking {
        var n = 0
        val s = BookmarkStore(rowsKv) { "u-${++n}" }
        clipped(s, 10.0)
        clipped(s, 500.0)
        // The first clip drains the battery below the floor: the second must not start.
        transcriber.onCall = { gates.battery = 14 }
        val r = runner(s).run()
        assertEquals(1, r.done)
        assertEquals(1, r.left)
        assertEquals("battery", r.refused!!.code)
        assertEquals(1, transcriber.calls)
    }

    @Test
    fun aRunIsIdempotent() = runBlocking {
        val s = rows()
        clipped(s)
        runner(s).run()
        val second = runner(s).run()
        assertEquals(0, second.done)
        assertEquals(1, transcriber.calls)
        assertEquals(1, abs.titles)
    }

    @Test
    fun aFailedClipKeepsItsClipAndItsErrorAndIsTriedAgainNextRun() = runBlocking {
        val s = rows()
        val before = clipped(s)
        transcriber.text = null
        val r = runner(s).run()
        assertEquals(0, r.done)
        assertEquals(1, transcriber.calls)
        val row = s.get("u-1")!!
        assertEquals(BookmarkState.CLIPPED, row.state)
        assertEquals("unsupported", row.transcribeError)
        assertEquals(before.clipPath, row.clipPath)
        assertTrue(File(row.clipPath!!).isFile)
        transcriber.text = "now it works"
        assertEquals(1, runner(s).run().done)
        assertNull(s.get("u-1")!!.transcribeError)
    }

    @Test
    fun anEmptyResultIsAnErrorNotATranscript() = runBlocking {
        val s = rows()
        clipped(s)
        transcriber.text = "   "
        runner(s).run()
        assertEquals("empty", s.get("u-1")!!.transcribeError)
        assertNull(s.get("u-1")!!.transcript)
    }

    @Test
    fun cancellationLeavesTheRowAsItWas() {
        val s = rows()
        clipped(s)
        transcriber.onCall = { throw CancellationException("playback started") }
        try {
            runBlocking { runner(s).run() }
            fail("expected cancellation")
        } catch (e: CancellationException) {
        }
        assertEquals(BookmarkState.CLIPPED, s.get("u-1")!!.state)
        assertNull(s.get("u-1")!!.transcribeError)
    }

    @Test
    fun theTitleWaitsForOfflineAndForTheServerToHaveTheBookmark() = runBlocking {
        val s = rows()
        clipped(s)
        abs.online = false
        runner(s).run()
        assertEquals(BookmarkState.TRANSCRIBED, s.get("u-1")!!.state)
        assertFalse(s.get("u-1")!!.titleSent)
        abs.online = true
        runner(s).run()
        assertEquals(BookmarkState.TITLED, s.get("u-1")!!.state)
        assertEquals(1, transcriber.calls)
    }

    @Test
    fun aRowWhoseAbsBookmarkIsStillQueuedIsFlushedThenTitled() = runBlocking {
        val s = rows()
        clipped(s, synced = false)
        BookmarkQueue(queueKv).add(PendingBookmark("li-1", 10, "placeholder", 1))
        runner(s).run()
        assertEquals(1, abs.creates)
        assertTrue(s.get("u-1")!!.absSynced)
        assertEquals(BookmarkState.TITLED, s.get("u-1")!!.state)
        assertTrue(BookmarkQueue(queueKv).all().isEmpty())
    }

    @Test
    fun aQueuedRowKeepsItsStateWhenTheTitleIsSent() = runBlocking {
        val s = rows()
        clipped(s)
        runner(s).run()
        // Dart queued the quote after the title: a later change of state is allowed and the title stays sent.
        s.update("u-1") { it.copy(state = BookmarkState.QUEUED) }
        runner(s).run()
        assertEquals(BookmarkState.QUEUED, s.get("u-1")!!.state)
        assertTrue(s.get("u-1")!!.titleSent)
        assertEquals(1, abs.titles)
    }

    /// An engine that gives timed sentences, during which something else happens to the rows.
    private fun timed(during: () -> Unit, words: String?) = object : Transcriber {
        override val lastError: String? = null
        override fun available() = true
        override suspend fun transcribe(clip: File, language: String?): String? = words
        override suspend fun transcribeTimed(clip: File, language: String?): Transcript? {
            during()
            return words?.let { Transcript(it, listOf(TimedSentence(it, 0.5, 9.0))) }
        }
    }

    private fun runnerWith(rows: BookmarkStore, engine: Transcriber, makeClip: suspend (BookmarkRow) -> Boolean = { false }) =
        TranscriptionRunner(
            rows = rows, gates = gates, transcriber = engine, minBattery = { 15 },
            makeClip = makeClip, capturing = { false },
            sendTitle = { i, t, title -> abs.retitle(i, t, title) },
        )

    @Test
    fun wordsTypedWhileTheClipIsHeardAreNotWrittenOver() = runBlocking {
        val s = rows()
        clipped(s)
        runnerWith(s, timed({ s.setWords("u-1", null, "Typed by hand.") }, "Heard by the phone.")).run()
        val row = s.get("u-1")!!
        assertEquals("Typed by hand.", row.transcript)
        assertTrue(row.sentences.isEmpty())
        assertNull(row.transcribeError)
        // and the title is made from them
        assertEquals("Typed by hand.", abs.bookmarks["li-1:10"])
    }

    @Test
    fun aWholeTextTypedAsThePhoneFinishesReplacesItsSentences() = runBlocking {
        val s = rows()
        clipped(s)
        runnerWith(s, TimedFake()).run()
        // the box was opened while the clip had no words, and ticked after they arrived
        s.setWords("u-1", null, "Typed by hand.")
        assertEquals("Typed by hand.", s.get("u-1")!!.transcript)
        assertTrue(s.get("u-1")!!.sentences.isEmpty())
    }

    @Test
    fun aRunThatHearsNothingPutsNoErrorOnWordsTypedMeanwhile() = runBlocking {
        for (heard in listOf(null, "  ")) {
            val s = BookmarkStore(MapKeyValue()) { "u-1" }
            clipped(s)
            runnerWith(s, timed({ s.setWords("u-1", null, "Typed by hand.") }, heard)).run()
            assertEquals("Typed by hand.", s.get("u-1")!!.transcript)
            assertNull("after hearing $heard", s.get("u-1")!!.transcribeError)
        }
    }

    @Test
    fun aClipThatCannotBeMadePutsNoErrorOnWordsTypedMeanwhile() = runBlocking {
        val s = rows()
        s.press("li-1", "B", "A", ItemMeta(), 20.0, "", 1)
        runnerWith(s, transcriber, makeClip = { s.setWords(it.uuid, null, "Typed by hand."); false }).run()
        assertEquals("Typed by hand.", s.get("u-1")!!.transcript)
        assertNull(s.get("u-1")!!.transcribeError)
    }

    @Test
    fun clearingEveryWordLetsThePhoneHearTheClipAgainAndSendsNoSecondTitle() = runBlocking {
        val s = rows()
        clipped(s)
        runnerWith(s, TimedFake()).run()
        assertEquals(BookmarkState.TITLED, s.get("u-1")!!.state)
        // every sentence emptied, one after the other
        s.setWords("u-1", listOf("", "Two."), null)
        assertEquals(" Two.", s.get("u-1")!!.transcript)
        s.setWords("u-1", listOf("", ""), null)
        val cleared = s.get("u-1")!!
        assertNull(cleared.transcript)
        assertTrue(cleared.sentences.isEmpty())
        assertEquals(BookmarkState.CLIPPED, cleared.state)
        assertTrue(cleared.titleSent)
        assertEquals(1, runner(s).waiting())
        assertEquals(1, runner(s).run().done)
        assertTrue(s.get("u-1")!!.transcript!!.startsWith("Call me Ishmael"))
        assertEquals(BookmarkState.TRANSCRIBED, s.get("u-1")!!.state)
        assertEquals(1, abs.titles)
        assertEquals(0, abs.creates)
        assertEquals(1, abs.bookmarks.size)
    }

    @Test
    fun clearingBeforeTheTitleWasSentSendsItOnceForTheNewWords() = runBlocking {
        val s = rows()
        clipped(s)
        abs.online = false
        runner(s).run()
        s.setWords("u-1", null, " \n ")
        assertEquals(BookmarkState.CLIPPED, s.get("u-1")!!.state)
        abs.online = true
        transcriber.text = "Heard the second time."
        runner(s).run()
        assertEquals(1, abs.titles)
        assertEquals("Heard the second time.", abs.bookmarks["li-1:10"])
    }

    @Test
    fun aClearedRowThatWasAlreadyAddedStaysAddedAndGetsWordsAgain() = runBlocking {
        val s = rows()
        clipped(s)
        runner(s).run()
        s.update("u-1") { it.copy(state = BookmarkState.QUEUED) }
        s.setWords("u-1", null, "")
        assertEquals(BookmarkState.QUEUED, s.get("u-1")!!.state)
        assertNull(s.get("u-1")!!.transcript)
        assertEquals(1, runner(s).waiting())
        assertEquals(1, runner(s).run().done)
        assertEquals(BookmarkState.QUEUED, s.get("u-1")!!.state)
        assertNotNull(s.get("u-1")!!.transcript)
        assertEquals(1, abs.titles)
    }

    @Test
    fun aPendingRowWithNoClipCanBeTypedAndClearedAgain() = runBlocking {
        val s = rows()
        s.press("li-1", "B", "A", ItemMeta(), 20.0, "", 1)
        runner(s).run()
        assertEquals("no_audio", s.get("u-1")!!.transcribeError)
        s.setWords("u-1", null, "Typed by hand.")
        assertNull(s.get("u-1")!!.transcribeError)
        assertEquals(0, runner(s).waiting())
        s.setWords("u-1", null, "")
        assertEquals(BookmarkState.PENDING, s.get("u-1")!!.state)
        assertEquals(1, runner(s).waiting())
    }

    @Test
    fun aClearedAddedRowWithNoAudioIsNotTriedOnEveryRun() = runBlocking {
        val s = rows()
        s.press("li-1", "B", "A", ItemMeta(), 20.0, "", 1)
        s.setWords("u-1", null, "Typed by hand.")
        s.update("u-1") { it.copy(state = BookmarkState.QUEUED) }
        s.setWords("u-1", null, "")
        assertEquals(1, runner(s).waiting())
        runner(s).run()
        assertEquals(BookmarkState.QUEUED, s.get("u-1")!!.state)
        assertEquals(0, runner(s).waiting())
    }

    @Test
    fun aRowAnEarlierReleaseSavedWithEmptyWordsIsHeardAgain() {
        fun stored(state: String, words: String) = BookmarkRow.fromJson(
            org.json.JSONObject()
                .put("uuid", "u").put("itemId", "i").put("positionSeconds", 5.0).put("state", state)
                .put("clipPath", "/x/u.m4a").put("transcript", words)
                .put("sentences", org.json.JSONArray().put(org.json.JSONObject().put("text", "").put("start", 0.5).put("end", 3.0))),
        )
        for (state in listOf("clipped", "transcribed", "titled")) {
            val row = stored(state, "")
            assertNull(row.transcript)
            assertTrue(row.sentences.isEmpty())
            assertEquals(BookmarkState.CLIPPED, row.state)
        }
        assertEquals(BookmarkState.QUEUED, stored("queued", " ").state)
        assertNull(stored("queued", " ").transcript)
        assertEquals("Kept.", stored("transcribed", "Kept.").transcript)
    }

    @Test
    fun aCorrectedSentenceKeepsItsTimesAndTheOthers() = runBlocking {
        val s = rows()
        clipped(s)
        runnerWith(s, TimedFake()).run()
        s.setWords("u-1", listOf("One!", "Two."), null)
        val row = s.get("u-1")!!
        assertEquals("One! Two.", row.transcript)
        assertEquals(listOf("One!", "Two."), row.sentences.map { it.text })
        assertEquals(listOf(0.5, 3.0), row.sentences.map { it.start })
    }

    @Test
    fun aPendingRowWithNoClipGetsOneMadeFromTheFile() = runBlocking {
        val s = rows()
        s.press("li-1", "B", "A", ItemMeta(), 20.0, "", 1)
        makeClipWorks = true
        val r = runner(s).run()
        assertEquals(1, r.done)
        assertEquals(BookmarkState.TRANSCRIBED, s.get("u-1")!!.state)
    }

    @Test
    fun aPendingRowThatIsStillBeingCapturedIsNotWaitingYet() = runBlocking {
        val s = rows()
        s.press("li-1", "B", "A", ItemMeta(), 20.0, "", 1)
        capturingNow = setOf("u-1")
        val r = runner(s).run()
        assertEquals(0, r.done)
        assertEquals(0, r.left)
        assertEquals(0, transcriber.calls)
    }

    @Test
    fun aRowWithNoAudioToSliceIsMarkedAndLeftAloneUntilAskedForByName() = runBlocking {
        val s = rows()
        s.press("li-1", "B", "A", ItemMeta(), 20.0, "", 1)
        val r = runner(s).run()
        assertEquals(0, r.done)
        assertEquals("no_audio", s.get("u-1")!!.transcribeError)
        assertEquals(0, runner(s).waiting())
        // The book got downloaded: asking by name tries again.
        makeClipWorks = true
        assertEquals(1, runner(s).run("u-1").done)
        assertNull(s.get("u-1")!!.transcribeError)
    }

    @Test
    fun runningOneRowLeavesTheOthers() = runBlocking {
        var n = 0
        val s = BookmarkStore(rowsKv) { "u-${++n}" }
        clipped(s, 10.0)
        clipped(s, 500.0)
        val r = runner(s).run("u-2")
        assertEquals(1, r.done)
        assertEquals(1, r.left)
        assertNull(s.get("u-1")!!.transcript)
        assertNotNull(s.get("u-2")!!.transcript)
    }

    private fun assertNotNull(x: Any?) = assertTrue(x != null)
}

/// "Kill the process after each step": every step ends by rebuilding every object from what was persisted, and
/// the server must hold exactly one bookmark and the store exactly one row at every point.
class KillAfterEachStepTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val rowsKv = MapKeyValue()
    private val queueKv = MapKeyValue()
    private val abs = FakeAbs()
    private val gates = FakeGates()
    private val transcriber = FakeTranscriber()

    private class Kill : RuntimeException("process killed")

    private class World(
        val rows: BookmarkStore,
        val queue: BookmarkQueue,
    )

    /// A fresh "process": everything rebuilt from the persisted key-value maps.
    private fun boot() = World(BookmarkStore(rowsKv) { "u-1" }, BookmarkQueue(queueKv))

    private fun flusher(w: World, killAfterSend: Boolean = false) = BookmarkFlusher(w.queue, w.rows) { i, t, n ->
        abs.create(i, t, n)
        if (killAfterSend) throw Kill()
    }

    private fun runner(w: World, killBeforeTitle: Boolean = false) = TranscriptionRunner(
        rows = w.rows, gates = gates, transcriber = transcriber, minBattery = { 15 },
        makeClip = { false }, capturing = { false },
        sendTitle = { i, t, title ->
            if (killBeforeTitle) throw Kill()
            abs.retitle(i, t, title)
        },
        flushBookmarks = { flusher(w).flush() },
    )

    private fun check(w: World, rows: Int = 1) {
        assertEquals(rows, w.rows.all().size)
        assertTrue("ABS holds at most one bookmark", abs.bookmarks.size <= 1)
    }

    @Test
    fun oneBookmarkAndOneRowSurviveAKillAfterEveryStep() = runBlocking {
        // Step 1: the row is written first.
        var w = boot()
        val (row, _) = w.rows.press("li-1", "Moby-Dick", "H. Melville", ItemMeta(), 600.4, "Ch 1", 1)
        w = boot()
        check(w)
        assertEquals(BookmarkState.PENDING, w.rows.get(row.uuid)!!.state)

        // Step 2: the ABS bookmark is queued.
        w.queue.add(PendingBookmark("li-1", row.time, "Jan 01", 1))
        w = boot()
        check(w)
        assertEquals(1, w.queue.all().size)

        // Step 3: sent, killed before the queue entry is removed. The next boot sends it again to the same key.
        try {
            flusher(w, killAfterSend = true).flush()
            fail("expected the kill")
        } catch (e: Kill) {
        }
        w = boot()
        check(w)
        assertEquals(1, w.queue.all().size)
        flusher(w).flush()
        w = boot()
        check(w)
        assertEquals(2, abs.creates)
        assertEquals(1, abs.bookmarks.size)
        assertTrue(w.queue.all().isEmpty())
        assertTrue(w.rows.get(row.uuid)!!.absSynced)

        // Step 4: the clip is saved.
        val clip = tmp.newFile("u-1.m4a")
        w.rows.update(row.uuid) { it.copy(clipPath = clip.path, state = BookmarkState.CLIPPED) }
        w = boot()
        check(w)
        assertEquals(BookmarkState.CLIPPED, w.rows.get(row.uuid)!!.state)

        // Step 5: transcribed, killed before the title is sent.
        try {
            runner(w, killBeforeTitle = true).run()
            fail("expected the kill")
        } catch (e: Kill) {
        }
        w = boot()
        check(w)
        assertEquals(BookmarkState.TRANSCRIBED, w.rows.get(row.uuid)!!.state)
        assertEquals(1, transcriber.calls)

        // Step 6: the next run sends the title and does not transcribe again.
        runner(w).run()
        w = boot()
        check(w)
        assertEquals(BookmarkState.TITLED, w.rows.get(row.uuid)!!.state)
        assertEquals(1, transcriber.calls)
        assertEquals(1, abs.titles)
        assertEquals(1, abs.bookmarks.size)
        assertEquals(1, w.rows.all().size)
        assertTrue(File(w.rows.get(row.uuid)!!.clipPath!!).isFile)
    }

    @Test
    fun aKillBetweenThePressAndTheQueueStillLeavesTheRow() {
        var w = boot()
        w.rows.press("li-1", "B", "A", ItemMeta(), 1.0, "", 1)
        // Killed before the queue entry: the row exists, the server has nothing, and nothing was lost that matters.
        w = boot()
        assertEquals(1, w.rows.all().size)
        assertTrue(w.queue.all().isEmpty())
        assertTrue(abs.bookmarks.isEmpty())
    }

    @Test
    fun aRepeatedPressAfterARebootDoesNotMakeASecondRow() {
        var w = boot()
        val a = w.rows.press("li-1", "B", "A", ItemMeta(), 100.2, "", 1)
        w = boot()
        val b = w.rows.press("li-1", "B", "A", ItemMeta(), 100.7, "", 2)
        assertEquals(a.first.uuid, b.first.uuid)
        assertFalse(b.second)
        assertEquals(1, w.rows.all().size)
    }
}
