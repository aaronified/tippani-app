package io.github.aaronified.tippani.listen.clips

/// One word with the seconds it starts and ends, from the start of the clip. [estimated] is true when the engine gave
/// no time for the word and it was worked out (shared over the speech it lies in by length); false when the engine
/// measured it. [speaker] is the voice that says it ("S1", "S2", in the order they first speak), or null when nothing
/// told the voices apart.
data class TimedWord(
    val text: String,
    val start: Double,
    val end: Double,
    val estimated: Boolean = false,
    val speaker: String? = null,
)

/// A sentence with the time it starts and ends, in seconds from the start of the clip, and its words. [words] is empty
/// on a row transcribed before words were kept. [speaker] is the voice that says most of it, or null. [cutStart] says
/// the clip began in the middle of this sentence, [cutEnd] that the clip ended before it did.
data class TimedSentence(
    val text: String,
    val start: Double,
    val end: Double,
    val words: List<TimedWord> = emptyList(),
    val speaker: String? = null,
    val cutStart: Boolean = false,
    val cutEnd: Boolean = false,
)

/// The words of a clip and where each sentence is.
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

/// Which of a model folder's files do what. The server names its files as it likes; the model's role is in the name.
///
/// [segmentation] and [speaker] are the two models that tell voices apart (a pyannote segmentation model and a speaker
/// embedding model). They are optional: a folder without them transcribes as before and names no speaker.
class ModelFiles(
    val encoder: String,
    val decoder: String,
    val tokens: String,
    val vad: String,
    val segmentation: String? = null,
    val speaker: String? = null,
) {
    /// True when both voice models are there.
    val canTellVoices: Boolean get() = segmentation != null && speaker != null

    /// True for an OpenAI `.en` export, which reads English only; any other export is multilingual.
    val englishOnly: Boolean get() = ENGLISH_ONLY.containsMatchIn(encoder)

    /// The Whisper language code to decode a clip in [tag] with, or null when this model cannot read that language
    /// (an English-only model asked for another one). A multilingual model gets the clip's own language, not "en".
    fun languageFor(tag: String?): String? {
        val code = LanguageTag.of(tag).substringBefore('-').lowercase()
        if (code.isEmpty()) return null
        return if (englishOnly && code != "en") null else code
    }

    companion object {
        private val ENGLISH_ONLY = Regex("""\.en[-.]""")
        private val SPEAKER_HINTS = listOf("speaker", "embedding", "titanet", "voxceleb", "eres2net", "campplus")

        /// The four files in [names], or null when one is missing. Partial downloads (`.part`) are never picked.
        fun find(names: List<String>): ModelFiles? {
            val ok = names.filter { !it.endsWith(".part") }
            val encoder = ok.firstOrNull { it.contains("encoder", true) && it.endsWith(".onnx") }
            val decoder = ok.firstOrNull { it.contains("decoder", true) && it.endsWith(".onnx") }
            val tokens = ok.firstOrNull { it.endsWith("tokens.txt") }
            val vad = ok.firstOrNull { it.contains("silero", true) && it.endsWith(".onnx") }
            if (encoder == null || decoder == null || tokens == null || vad == null) return null
            val taken = setOf(encoder, decoder, vad)
            val rest = ok.filter { it.endsWith(".onnx") && it !in taken }
            val segmentation = rest.firstOrNull { it.contains("segmentation", true) }
            val speaker = rest.firstOrNull { n -> n != segmentation && SPEAKER_HINTS.any { n.contains(it, true) } }
            return ModelFiles(encoder, decoder, tokens, vad, segmentation, speaker)
        }
    }
}

/// What a model folder gives the reader, from the folder's id and the files it holds, as the speech settings say it in
/// "Word times" and "Speakers". Dart's `SpeechModelFeatures` is the same rule on the other side of the channel.
///
/// A Whisper export with attention outputs is the only one that measures word times, and nothing in a file's bytes
/// says so cheaply, so the server names such a model `...-attention-...`; speakers need both voice models in the folder.
class ModelCapabilities(val wordTimes: Boolean, val speakers: Boolean, val multilingual: Boolean) {
    companion object {
        fun of(id: String, names: List<String>): ModelCapabilities? {
            val files = ModelFiles.find(names) ?: return null
            return ModelCapabilities(
                wordTimes = id.contains("attention", true),
                speakers = files.canTellVoices,
                multilingual = !files.englishOnly,
            )
        }
    }
}
