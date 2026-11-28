package io.github.aaronified.tippani.listen.clips

import android.content.Context
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.AudioProcessor.UnhandledAudioFormatException
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.audio.ForwardingAudioSink
import java.nio.ByteBuffer
import java.nio.ByteOrder

/// What the tap needs of the audio sink, written down so a test can read it: float output stays off so the
/// custom processor sees 16-bit PCM, and offload and tunnelling are never enabled (either one bypasses the
/// processor chain).
object TapSinkSettings {
    const val FLOAT_OUTPUT = false
    const val OFFLOAD = false
    const val TUNNELLING = false
}

/// An audio processor that passes audio through untouched and copies it, as mono 16 kHz, into a [PcmRing].
///
/// Media3 runs custom processors after the conversion to 16-bit and before silence skipping and Sonic (the
/// speed change), so the tap hears the book at 1x. It accepts only 16-bit PCM. A flush (a seek, a new stream)
/// clears the ring.
class PcmTap(val ring: PcmRing = PcmRing(), val heard: HeardClock = HeardClock()) : BaseAudioProcessor() {
    private var resampler: PcmResampler? = null
    private var channels = 1

    /// Set by [TapAudioSink] when a new buffer comes in; the next samples written start at that media time.
    @Volatile
    private var pendingAnchorUs = NO_ANCHOR

    /// Tells the tap that the next buffer it is given starts at [mediaUs].
    fun noteBuffer(mediaUs: Long) {
        pendingAnchorUs = mediaUs
    }

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT) throw UnhandledAudioFormatException(inputAudioFormat)
        if (inputAudioFormat.channelCount < 1 || inputAudioFormat.sampleRate < 1) throw UnhandledAudioFormatException(inputAudioFormat)
        channels = inputAudioFormat.channelCount
        resampler = PcmResampler(inputAudioFormat.sampleRate, channels)
        return inputAudioFormat
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val remaining = inputBuffer.remaining()
        if (remaining == 0) return
        val r = resampler
        if (r != null) {
            val view = inputBuffer.duplicate().order(ByteOrder.nativeOrder())
            val frameBytes = 2 * channels
            val usable = remaining - remaining % frameBytes
            val shorts = ShortArray(usable / 2)
            view.asShortBuffer().get(shorts)
            val mono = r.feed(shorts)
            val anchor = pendingAnchorUs
            if (anchor != NO_ANCHOR) {
                ring.anchor(anchor)
                pendingAnchorUs = NO_ANCHOR
            }
            ring.append(mono)
        }
        replaceOutputBuffer(remaining).put(inputBuffer).flip()
    }

    override fun onFlush() {
        resampler = resampler?.let { PcmResampler(inputAudioFormat.sampleRate, channels) }
        pendingAnchorUs = NO_ANCHOR
        heard.reset()
        ring.clear()
    }

    override fun onReset() {
        resampler = null
        pendingAnchorUs = NO_ANCHOR
        heard.reset()
        ring.clear()
    }

    private companion object {
        const val NO_ANCHOR = Long.MIN_VALUE
    }
}

/// Wraps the real sink to hand the tap the media time of each buffer and to learn where playback is.
private class TapAudioSink(delegate: AudioSink, private val tap: PcmTap) : ForwardingAudioSink(delegate) {
    private var midBuffer = false

    override fun handleBuffer(buffer: ByteBuffer, presentationTimeUs: Long, encodedAccessUnitCount: Int): Boolean {
        // The renderer offers the same buffer again until the sink has taken all of it: anchor it once.
        if (!midBuffer) tap.noteBuffer(presentationTimeUs)
        val taken = super.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        midBuffer = !taken
        return taken
    }

    override fun flush() {
        midBuffer = false
        super.flush()
    }

    override fun getCurrentPositionUs(sourceEnded: Boolean): Long {
        val p = super.getCurrentPositionUs(sourceEnded)
        if (p != AudioSink.CURRENT_POSITION_NOT_SET) tap.heard.note(p, SystemClock.elapsedRealtime())
        return p
    }
}

/// ExoPlayer's renderers, with the tap in the audio sink. Everything else is the default.
class TapRenderersFactory(context: Context, private val tap: PcmTap) : DefaultRenderersFactory(context) {
    override fun buildAudioSink(context: Context, enableFloatOutput: Boolean, enableAudioTrackPlaybackParams: Boolean): AudioSink {
        val sink = DefaultAudioSink.Builder(context)
            .setEnableFloatOutput(TapSinkSettings.FLOAT_OUTPUT)
            .setEnableAudioTrackPlaybackParams(enableAudioTrackPlaybackParams)
            .setAudioProcessors(arrayOf<AudioProcessor>(tap))
            .build()
        return TapAudioSink(sink, tap)
    }
}
