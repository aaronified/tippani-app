package io.github.aaronified.tippani.listen.clips

/// One piece of speech the voice detector cut out of a clip, with what the model read in it. Times are seconds from the
/// start of the clip.
class Fragment(val text: String, val start: Double, val end: Double)

/// A sentence with the time it starts and ends, in seconds from the start of the clip.
data class TimedSentence(val text: String, val start: Double, val end: Double)

/// The words of a clip and where each sentence is. [sentences] is empty from a speech engine that gives no times.
class Transcript(val text: String, val sentences: List<TimedSentence>)

/// Whisper writes a tag where there is no speech: `[BLANK_AUDIO]`, `(music)`, `[ Silence ]`, `*sigh*`, a music note.
/// A text that is only such tags says nothing and is dropped. Text with words in it is left as it is, brackets and all,
/// because a narrator's "(he said)" is words.
object BracketTags {
    private const val ONE = """(?:\[[^\]]*\]|\([^)]*\)|\*[^*]*\*|[♪♫]+)"""
    private val ONLY_TAGS = Regex("""^\s*$ONE(?:\s*$ONE)*\s*$""")

    /// True when [text] is empty or nothing but tags.
    fun isOnlyTags(text: String): Boolean = text.isBlank() || ONLY_TAGS.matches(text)

    /// [text] trimmed, or "" when it is only tags.
    fun clean(text: String): String = if (isOnlyTags(text)) "" else text.trim()
}

/// Whisper gives no times, so a sentence's time is the start of the first voice-detector piece it is made of. The
/// detector cuts at pauses and commas, not at the ends of sentences, so pieces are put together until one ends with a
/// full stop, a question mark, an exclamation mark or an ellipsis. A piece that ends at an abbreviation ("Mr.") or an
/// initial ("J.") does not end a sentence. Pieces with no words (only tags) are left out first. A piece that holds
/// several sentences stays one: the model gives no time inside it.
object SentenceGrouper {
    private val TERMINAL = Regex("""[.!?…]["'”’)\]]*$""")
    private val ABBREVIATIONS = setOf("mr", "mrs", "ms", "dr", "st", "jr", "sr", "prof", "vs", "etc", "mt", "capt", "col", "gen", "lt", "sgt", "rev", "hon")

    fun group(fragments: List<Fragment>): List<TimedSentence> {
        val out = ArrayList<TimedSentence>()
        var text = StringBuilder()
        var start = 0.0
        var end = 0.0
        for (f in fragments) {
            val t = BracketTags.clean(f.text)
            if (t.isEmpty()) continue
            if (text.isEmpty()) start = f.start else text.append(' ')
            text.append(t)
            end = f.end
            if (endsSentence(t)) {
                out.add(TimedSentence(text.toString(), start, end))
                text = StringBuilder()
            }
        }
        if (text.isNotEmpty()) out.add(TimedSentence(text.toString(), start, end))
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
}

/// Which of a model folder's files do what. The server names its files as it likes; the model's role is in the name.
class ModelFiles(val encoder: String, val decoder: String, val tokens: String, val vad: String) {
    companion object {
        /// The four files in [names], or null when one is missing. Partial downloads (`.part`) are never picked.
        fun find(names: List<String>): ModelFiles? {
            val ok = names.filter { !it.endsWith(".part") }
            val encoder = ok.firstOrNull { it.contains("encoder", true) && it.endsWith(".onnx") }
            val decoder = ok.firstOrNull { it.contains("decoder", true) && it.endsWith(".onnx") }
            val tokens = ok.firstOrNull { it.endsWith("tokens.txt") }
            val vad = ok.firstOrNull { it.contains("silero", true) && it.endsWith(".onnx") }
            return if (encoder == null || decoder == null || tokens == null || vad == null) null else ModelFiles(encoder, decoder, tokens, vad)
        }
    }
}
