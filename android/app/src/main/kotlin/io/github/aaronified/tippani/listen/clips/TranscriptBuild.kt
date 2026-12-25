package io.github.aaronified.tippani.listen.clips

import kotlin.math.max
import kotlin.math.min

/// From what a speech engine gives to sentences with timed words. All pure, so JVM tests cover it.
///
/// Why this exists: the voice detector used to cut a clip at every 0.4 s pause and each piece was read alone. The model
/// ends whatever it is given with a full stop and starts it with a capital, so a breath in the middle of a sentence
/// became a sentence end ("...the American system of jurisprudence." / "or affect our objectivity."). Now the pieces
/// are packed into long chunks cut at the longest pause ([ChunkPacker]), the model reads each chunk whole, and a
/// sentence ends at punctuation the model wrote inside a chunk, at a chunk edge only when there is a real pause there,
/// or at a long pause between measured words ([SentenceBuilder]).

/// A stretch of speech in the clip, in seconds from its start.
data class Span(val start: Double, val end: Double) {
    val length: Double get() = end - start
}

/// What one chunk of the clip gave: its words in order. [measured] is false when every time in it was worked out.
class ChunkWords(val words: List<TimedWord>) {
    val measured: Boolean get() = words.isNotEmpty() && words.none { it.estimated }
}

/// One stretch in which one voice speaks, as a diarisation model gives it. [speaker] is the model's own number.
data class SpeakerTurn(val start: Double, val end: Double, val speaker: Int)

/// Packs the voice detector's pieces into chunks the model can read in one go.
object ChunkPacker {
    /// Whisper reads 30 seconds; a chunk is kept under that.
    const val MAX_SECONDS = 28.0

    /// A chunk is cut in its last [CHOICE_SECONDS], at the longest pause there, so the cut falls where the narrator
    /// stopped and not where the room ran out.
    const val CHOICE_SECONDS = 14.0

    /// The audio given to the model before a chunk's first speech. The detector calls something speech only once it has
    /// heard a quarter of a second of it without a break, and starts the piece there: a short first word and the stop
    /// after it ("Not to...") lie before that, and were never read (#435).
    const val LEAD_ROOM = 0.5

    /// The audio given after a chunk's last speech, for a soft last sound the detector had already stopped hearing.
    const val TAIL_ROOM = 0.35

    /// The most audio one chunk may be, room included. sherpa-onnx reads 29.5 s of it and drops the rest.
    const val MAX_WINDOW = 29.4

    /// The stretch of a clip of [clipSeconds] to give the model for each of [chunks]: its speech with [LEAD_ROOM] before
    /// and [TAIL_ROOM] after. Two neighbours never share audio, which would write a word twice: where the pause between
    /// them is too short for both rooms, the earlier takes at most half of it and the later the rest.
    fun windows(chunks: List<List<Span>>, clipSeconds: Double): List<Span> = chunks.indices.map { i ->
        val start = chunks[i].first().start
        val end = chunks[i].last().end
        val before = if (i == 0) start else max(0.0, start - chunks[i - 1].last().end)
        val after = if (i == chunks.size - 1) Double.MAX_VALUE else max(0.0, chunks[i + 1].first().start - end)
        // What the chunk before takes of the pause is not this one's to read.
        var lead = if (i == 0) min(LEAD_ROOM, before) else min(LEAD_ROOM, before - min(TAIL_ROOM, before / 2))
        var tail = min(TAIL_ROOM, after / 2)
        val spare = max(0.0, MAX_WINDOW - (end - start))
        if (lead + tail > spare) {
            tail = min(tail, spare / 2)
            lead = min(lead, spare - tail)
        }
        Span(max(0.0, start - lead), min(clipSeconds, end + tail))
    }

    /// [spans] in order, grouped. Each group runs from its first span's start to its last span's end, never more than
    /// [maxSeconds] unless a single span is longer (the detector's own limit keeps that from happening).
    fun pack(spans: List<Span>, maxSeconds: Double = MAX_SECONDS, choiceSeconds: Double = CHOICE_SECONDS): List<List<Span>> {
        val out = ArrayList<List<Span>>()
        var from = 0
        while (from < spans.size) {
            var to = from
            while (to + 1 < spans.size && spans[to + 1].end - spans[from].start <= maxSeconds) to++
            if (to + 1 < spans.size && to > from) {
                // More speech follows: end at the longest pause among the cuts that keep the chunk long enough.
                val earliest = spans[from].start + (maxSeconds - choiceSeconds)
                var best = to
                var bestGap = spans[to + 1].start - spans[to].end
                for (i in to - 1 downTo from) {
                    if (spans[i].end < earliest) break
                    val gap = spans[i + 1].start - spans[i].end
                    if (gap > bestGap + 1e-9) {
                        best = i
                        bestGap = gap
                    }
                }
                to = best
            }
            out.add(spans.subList(from, to + 1).toList())
            from = to + 1
        }
        return out
    }
}

/// Turns what the engine gave for one chunk into timed words.
object WordTimes {
    private val SPACE = Regex("\\s+")

    /// How long before the speech a chunk's first word may be said to start.
    private const val FIRST_WORD_ROOM = 0.15

    /// The words of [text] with times worked out, not measured: each speech span gets a share of the letters equal to
    /// its share of the speech, and each word a share of its span by its length. Every word is marked estimated.
    fun estimate(text: String, spans: List<Span>): List<TimedWord> {
        val words = text.trim().split(SPACE).filter { it.isNotEmpty() }
        val speech = spans.filter { it.length > 0 }
        if (words.isEmpty() || speech.isEmpty()) return emptyList()
        val total = speech.sumOf { it.length }
        val weights = words.map { weight(it) }
        val all = weights.sum()
        val out = ArrayList<TimedWord>(words.size)
        var done = 0.0
        var s = 0
        var before = 0.0
        for (i in words.indices) {
            // Where the word starts and ends on the line of speech with the pauses taken out.
            val a = done / all * total
            done += weights[i]
            val b = done / all * total
            while (s < speech.size - 1 && a >= before + speech[s].length - 1e-9) {
                before += speech[s].length
                s++
            }
            val start = speech[s].start + (a - before)
            // A word is kept inside the span it starts in, so a pause is never counted as part of a word.
            val end = min(speech[s].end, speech[s].start + (b - before))
            out.add(TimedWord(words[i], start, max(start, end), estimated = true))
        }
        return out
    }

    /// A word's share of the time: its letters, and a little more when a pause mark follows.
    private fun weight(word: String): Double {
        val letters = word.count { it.isLetterOrDigit() }.coerceAtLeast(1)
        val last = word.last()
        return letters + if (last in ".?!…") 3.0 else if (last in ",;:") 1.5 else 0.0
    }

    /// Words from the model's own tokens. [tokens] are Whisper's pieces (a piece that starts with a space starts a
    /// word), [starts] the second each begins, counted from the chunk's start, and [durations] how long each lasts
    /// (may be empty). [offset] is where the chunk starts in the clip and [spans] its speech, which bound a word's end
    /// when the model gave no duration. [text] is what the model read, to check the tokens against. Null when the times
    /// cannot be used (none given, a count that does not match, times that run backwards or past the chunk, tokens that
    /// do not make the words of [text]), and the caller estimates instead.
    fun fromTokens(text: String, tokens: List<String>, starts: FloatArray, durations: FloatArray, offset: Double, spans: List<Span>): List<TimedWord>? {
        if (tokens.isEmpty() || starts.size != tokens.size || spans.isEmpty()) return null
        val chunkEnd = spans.last().end
        val hasDurations = durations.size == tokens.size
        class Piece(val text: StringBuilder, val start: Double, var end: Double?)
        val pieces = ArrayList<Piece>()
        var last = -1.0
        for (i in tokens.indices) {
            val t = tokens[i]
            if (t.startsWith("<|") || t.isEmpty()) continue
            val at = offset + starts[i]
            if (starts[i].isNaN() || at < last - 0.05 || at > chunkEnd + 1.0) return null
            last = max(last, at)
            val end = if (hasDurations && durations[i] > 0f) at + durations[i] else null
            val bare = t.trim()
            if (bare.isEmpty()) continue
            val joins = !t.first().isWhitespace() && pieces.isNotEmpty()
            if (joins) {
                val p = pieces.last()
                p.text.append(bare)
                // A mark of punctuation adds nothing to how long the word is said.
                if (end != null && bare.any { it.isLetterOrDigit() }) p.end = end
            } else {
                pieces.add(Piece(StringBuilder(bare), at, end))
            }
        }
        val want = text.trim().split(SPACE).count { it.isNotEmpty() }
        if (pieces.isEmpty() || Math.abs(pieces.size - want) > max(2, want / 5)) return null
        // The model's alignment starts its first word where the audio it was given starts, silence and all. That one time
        // is held to just before the speech, or before the second word when that is earlier: the detector missed what
        // came first.
        val speechFrom = spans.first().start
        val earliest = min(speechFrom, pieces.getOrNull(1)?.start ?: speechFrom) - FIRST_WORD_ROOM
        return pieces.mapIndexed { i, p ->
            val next = if (i + 1 < pieces.size) pieces[i + 1].start else chunkEnd
            val start = if (i == 0) max(p.start, earliest) else p.start
            // With no duration a word lasts until the next one, but never over the pause after the speech it is in.
            val bound = spans.firstOrNull { start >= it.start - 0.05 && start < it.end }?.end ?: next
            val end = (p.end ?: min(next, bound)).coerceIn(start, max(start, next))
            TimedWord(p.text.toString(), start, end)
        }
    }

    /// [sentence] with the words a reader corrected. The same number of words keep their times; otherwise the new
    /// words share the sentence's time by length and are marked estimated. The speaker stays.
    fun retext(sentence: TimedSentence, text: String): TimedSentence {
        if (sentence.words.isEmpty()) return sentence.copy(text = text)
        val fresh = text.trim().split(SPACE).filter { it.isNotEmpty() }
        val words = if (fresh.size == sentence.words.size) {
            sentence.words.mapIndexed { i, w -> w.copy(text = fresh[i]) }
        } else {
            estimate(text, listOf(Span(sentence.start, sentence.end))).map { it.copy(speaker = sentence.speaker) }
        }
        return sentence.copy(text = text, words = words)
    }
}

/// Puts the chunks' words into sentences.
object SentenceBuilder {
    /// A full stop the model wrote at the end of a chunk is believed only when the narrator paused this long there.
    /// The model ends every chunk with one, whether or not the sentence went on.
    const val EDGE_PAUSE = 0.5

    /// A pause this long ends a sentence that has no punctuation to end it, unless a comma says it goes on.
    const val LONG_PAUSE = 1.5

    /// Speech this close to the clip's first or last moment was cut by the clip's edge.
    const val CLIP_EDGE = 0.3

    private val TERMINAL = Regex("""[.!?…]["'”’)\]]*$""")
    private val ABBREVIATIONS = setOf("mr", "mrs", "ms", "dr", "st", "jr", "sr", "prof", "vs", "etc", "mt", "capt", "col", "gen", "lt", "sgt", "rev", "hon")

    /// Words the model capitalises only because they came first in a chunk. A name is never in this list, so a name
    /// that starts a chunk keeps its capital.
    private val PLAIN_STARTS = setOf(
        "a", "an", "the", "and", "or", "but", "nor", "so", "yet", "for", "of", "to", "in", "on", "at", "by", "with", "from", "into",
        "as", "if", "that", "than", "then", "which", "who", "whom", "whose", "when", "where", "while", "because", "although",
        "though", "unless", "until", "since", "is", "are", "was", "were", "be", "been", "has", "have", "had", "not", "it", "its",
        "he", "she", "they", "we", "you", "his", "her", "their", "our", "your", "this", "these", "those", "there", "sometimes",
        "even", "also", "only", "just", "still", "about", "after", "before", "over", "under", "between", "through", "without",
    )

    /// [chunks] in order; [clipSeconds] is the clip's length, or null when it is not known (no sentence is then marked
    /// as cut by the clip's end).
    fun build(chunks: List<ChunkWords>, clipSeconds: Double? = null): List<TimedSentence> {
        val words = ArrayList<TimedWord>()
        /// For each word, whether a sentence may end after it by a pause alone, and whether it is a chunk's last.
        val measuredAfter = ArrayList<Boolean>()
        val chunkLast = ArrayList<Boolean>()
        for (c in chunks) {
            val kept = dropTags(c.words)
            if (kept.isEmpty()) continue
            if (words.isNotEmpty()) {
                val gap = kept.first().start - words.last().end
                if (gap < EDGE_PAUSE) mend(words, kept)
            }
            for ((i, w) in kept.withIndex()) {
                words.add(w)
                measuredAfter.add(c.measured)
                chunkLast.add(i == kept.size - 1)
            }
        }
        if (words.isEmpty()) return emptyList()
        val out = ArrayList<TimedSentence>()
        var first = 0
        for (i in words.indices) {
            val w = words[i]
            val lastOfAll = i == words.size - 1
            val gap = if (lastOfAll) 0.0 else words[i + 1].start - w.end
            // A pause is where it seems to be only between measured words or at a chunk's edge (the detector's own cut).
            val gapKnown = chunkLast[i] || (measuredAfter[i] && measuredAfter[i + 1])
            val byMark = endsSentence(w.text)
            val byPause = !lastOfAll && gapKnown && gap >= LONG_PAUSE && w.text.last() !in ",;:—–-"
            if (byMark || byPause || lastOfAll) {
                out.add(sentence(words.subList(first, i + 1)))
                first = i + 1
            }
        }
        // The clip's own edges: speech that was already going when the clip began, or still going when it ended.
        val head = out.first()
        if (head.start < CLIP_EDGE) out[0] = head.copy(cutStart = true)
        val tail = out.last()
        if (!endsSentence(tail.text) || (clipSeconds != null && clipSeconds - tail.end < CLIP_EDGE)) out[out.size - 1] = out.last().copy(cutEnd = true)
        return out
    }

    private fun sentence(words: List<TimedWord>): TimedSentence =
        TimedSentence(words.joinToString(" ") { it.text }, words.first().start, words.last().end, words.toList())

    /// Two chunks met with no real pause, so the sentence went on over the edge: the full stop the model put at the
    /// end of the first is taken off, and the capital it gave an everyday word at the start of the second.
    private fun mend(before: ArrayList<TimedWord>, after: MutableList<TimedWord>) {
        val last = before.last()
        if (last.text.endsWith(".") && !last.text.endsWith("..") && last.text.length > 1 && endsSentence(last.text)) {
            before[before.size - 1] = last.copy(text = last.text.dropLast(1))
        } else if (endsSentence(last.text)) {
            return
        }
        val head = after.first()
        val bare = head.text.trimEnd { !it.isLetterOrDigit() }
        if (bare.lowercase() in PLAIN_STARTS && bare.first().isUpperCase() && bare.drop(1).none { it.isUpperCase() }) {
            after[0] = head.copy(text = head.text.replaceFirstChar { it.lowercase() })
        }
    }

    /// Whisper writes a tag where there is no speech (`[BLANK_AUDIO]`, `[ Silence ]`, a music note). Those are not
    /// words. Round brackets are left, because a narrator's "(he said)" is words; a chunk that is only tags was
    /// dropped before this.
    private fun dropTags(words: List<TimedWord>): MutableList<TimedWord> {
        val out = ArrayList<TimedWord>(words.size)
        var inside = false
        for (w in words) {
            val t = w.text
            if (!inside && t.startsWith("[")) inside = true
            if (inside) {
                if (t.trimEnd('.', ',', '!', '?').endsWith("]")) inside = false
                continue
            }
            if (t.all { it == '♪' || it == '♫' }) continue
            out.add(w)
        }
        return out
    }

    /// True when [piece] ends in terminal punctuation that is not an abbreviation's or an initial's full stop.
    fun endsSentence(piece: String): Boolean {
        val t = piece.trim()
        if (!TERMINAL.containsMatchIn(t)) return false
        // Only a lone full stop can be an abbreviation's; "?" "!" and "..." always end a sentence.
        if (!t.endsWith(".") || t.endsWith("..")) return true
        val last = t.trimEnd('.').substringAfterLast(' ')
        if (last.length == 1 && last[0].isUpperCase()) return false
        return last.lowercase() !in ABBREVIATIONS
    }

    /// The text of a clip from its sentences.
    fun text(sentences: List<TimedSentence>): String = sentences.joinToString(" ") { it.text }
}

/// Says which voice speaks each word and each sentence.
object Speakers {
    /// [sentences] with a speaker on every word a turn covers and on every sentence (the voice that says most of it).
    /// The voices are named "S1", "S2" in the order they first speak in the clip, whatever numbers the model used. No
    /// turns, no speakers: nothing is made up.
    fun assign(sentences: List<TimedSentence>, turns: List<SpeakerTurn>): List<TimedSentence> {
        val real = turns.filter { it.end > it.start }.sortedBy { it.start }
        if (real.isEmpty()) return sentences
        val names = HashMap<Int, String>()
        for (t in real) if (t.speaker !in names) names[t.speaker] = "S${names.size + 1}"
        return sentences.map { s ->
            val share = HashMap<String, Double>()
            val words = s.words.map { w ->
                val who = at(w.start, w.end, real)?.let { names[it] }
                if (who != null) share[who] = (share[who] ?: 0.0) + max(w.end - w.start, 0.01)
                w.copy(speaker = who)
            }
            val speaker = if (s.words.isEmpty()) at(s.start, s.end, real)?.let { names[it] } else share.maxByOrNull { it.value }?.key
            s.copy(words = words, speaker = speaker)
        }
    }

    /// The speaker whose turns cover most of [start] to [end], or null when none touches it.
    private fun at(start: Double, end: Double, turns: List<SpeakerTurn>): Int? {
        val cover = HashMap<Int, Double>()
        val mid = (start + end) / 2
        for (t in turns) {
            val o = min(end, t.end) - max(start, t.start)
            if (o > 0) cover[t.speaker] = (cover[t.speaker] ?: 0.0) + o else if (mid >= t.start && mid < t.end) cover[t.speaker] = (cover[t.speaker] ?: 0.0) + 1e-6
        }
        return cover.maxByOrNull { it.value }?.key
    }
}

/// Where the speech is in a clip, from loudness alone, for an engine that says nothing about time (the phone's
/// speech service). Not a voice detector: music counts as sound. It only finds the pauses, so estimated word times do
/// not run through them.
object LoudSpans {
    private const val FRAME = CLIP_RATE / 50

    fun of(pcm: ShortArray, minPause: Double = 0.3, minSpeech: Double = 0.1): List<Span> {
        val frames = pcm.size / FRAME
        if (frames == 0) return emptyList()
        val level = DoubleArray(frames) { f ->
            var sum = 0.0
            for (i in f * FRAME until (f + 1) * FRAME) sum += pcm[i].toDouble() * pcm[i]
            Math.sqrt(sum / FRAME)
        }
        val loud = level.sorted()[(frames * 0.95).toInt().coerceAtMost(frames - 1)]
        val floor = max(100.0, loud * 0.08)
        val raw = ArrayList<Span>()
        var from = -1
        for (f in 0..frames) {
            val on = f < frames && level[f] >= floor
            if (on && from < 0) from = f
            if (!on && from >= 0) {
                raw.add(Span(from / 50.0, f / 50.0))
                from = -1
            }
        }
        val joined = ArrayList<Span>()
        for (s in raw) {
            val last = joined.lastOrNull()
            if (last != null && s.start - last.end < minPause) joined[joined.size - 1] = Span(last.start, s.end) else joined.add(s)
        }
        return joined.filter { it.length >= minSpeech }
    }
}

/// The transcript of an engine that gives text and nothing else: sentences by their punctuation, words with estimated
/// times over [spans], no speaker.
object PlainTranscript {
    fun of(text: String, spans: List<Span>, clipSeconds: Double?): Transcript {
        val clean = BracketTags.clean(text)
        if (clean.isEmpty()) return Transcript("", emptyList())
        val words = WordTimes.estimate(clean, spans)
        // No pauses to place the words by: the text stands, with no times.
        if (words.isEmpty()) return Transcript(clean, emptyList())
        val sentences = SentenceBuilder.build(listOf(ChunkWords(words)), clipSeconds)
        return Transcript(SentenceBuilder.text(sentences), sentences)
    }
}

/// The names a reader gives a clip's voices.
object SpeakerNames {
    /// [names] with [speaker] called [name]; an empty name takes the name away.
    fun with(names: Map<String, String>, speaker: String, name: String?): Map<String, String> {
        val n = name?.trim().orEmpty()
        return if (n.isEmpty()) names - speaker else names + (speaker to n)
    }
}
