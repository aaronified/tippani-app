package io.github.aaronified.tippani.listen.clips

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/// The platform codecs, with no ffmpeg: AAC in M4A out, any audio file in. Not covered by JVM tests (they need
/// a device); the maths around them is.
object AacClip {
    const val BIT_RATE = 32_000
    private const val TIMEOUT_US = 10_000L

    /// Encodes 16 kHz mono [pcm] to [out] as AAC-LC in an M4A file. Written to a temporary name and renamed, so a
    /// kill leaves no half clip under the real name. Throws on a codec failure; the caller keeps the row pending.
    fun encode(pcm: ShortArray, out: File) {
        out.parentFile?.mkdirs()
        val tmp = File(out.parentFile, out.name + ".part")
        tmp.delete()
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, CLIP_RATE, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, BIT_RATE)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16 * 1024)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            muxer = MediaMuxer(tmp.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var track = -1
            val info = MediaCodec.BufferInfo()
            var fed = 0 // samples
            var inputDone = false
            var outputDone = false
            while (!outputDone) {
                if (!inputDone) {
                    val i = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (i >= 0) {
                        val buf = codec.getInputBuffer(i)!!
                        buf.clear()
                        val n = minOf(pcm.size - fed, buf.capacity() / 2)
                        val timeUs = fed * 1_000_000L / CLIP_RATE
                        if (n <= 0) {
                            codec.queueInputBuffer(i, 0, 0, timeUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            buf.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().put(pcm, fed, n)
                            codec.queueInputBuffer(i, 0, n * 2, timeUs, 0)
                            fed += n
                        }
                    }
                }
                val o = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                when {
                    o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                        muxerStarted = true
                    }
                    o >= 0 -> {
                        val data = codec.getOutputBuffer(o)!!
                        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                        if (info.size > 0 && muxerStarted) {
                            data.position(info.offset)
                            data.limit(info.offset + info.size)
                            muxer.writeSampleData(track, data, info)
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                    }
                }
            }
        } finally {
            try {
                codec.stop()
            } catch (e: Exception) {
            }
            codec.release()
            try {
                if (muxerStarted) muxer?.stop()
            } catch (e: Exception) {
            }
            try {
                muxer?.release()
            } catch (e: Exception) {
            }
        }
        out.delete()
        if (!tmp.renameTo(out)) throw java.io.IOException("rename")
    }
}

/// Decodes audio files to 16 kHz mono PCM.
object PcmDecoder {
    private const val TIMEOUT_US = 10_000L

    /// All of [file].
    fun decode(file: File): ShortArray = decodeRange(file, 0L, Long.MAX_VALUE)

    /// The part of [file] from [fromUs] to [toUs] (microseconds from its start), as 16 kHz mono. The cut is as
    /// exact as the decoder's buffers (a few tens of milliseconds).
    fun decodeRange(file: File, fromUs: Long, toUs: Long): ShortArray {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(file.path)
            var trackIndex = -1
            var inFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    trackIndex = i
                    inFormat = f
                    break
                }
            }
            if (trackIndex < 0 || inFormat == null) throw java.io.IOException("no audio track")
            extractor.selectTrack(trackIndex)
            if (fromUs > 0) extractor.seekTo(fromUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val c = MediaCodec.createDecoderByType(inFormat.getString(MediaFormat.KEY_MIME)!!)
            codec = c
            c.configure(inFormat, null, null, 0)
            c.start()
            val out = ShortArrayBuilder(1 shl 16)
            val info = MediaCodec.BufferInfo()
            var resampler: PcmResampler? = null
            var rate = 0
            var channels = 1
            var inputDone = false
            var outputDone = false
            while (!outputDone) {
                if (!inputDone) {
                    val i = c.dequeueInputBuffer(TIMEOUT_US)
                    if (i >= 0) {
                        val buf = c.getInputBuffer(i)!!
                        val n = extractor.readSampleData(buf, 0)
                        if (n < 0 || extractor.sampleTime > toUs) {
                            c.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            c.queueInputBuffer(i, 0, n, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val o = c.dequeueOutputBuffer(info, TIMEOUT_US)
                when {
                    o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val f = c.outputFormat
                        rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = if (f.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) f.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 1
                        resampler = PcmResampler(rate, channels)
                    }
                    o >= 0 -> {
                        val data = c.getOutputBuffer(o)
                        if (data != null && info.size > 0) {
                            if (resampler == null) {
                                val f = c.outputFormat
                                rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                                channels = if (f.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) f.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 1
                                resampler = PcmResampler(rate, channels)
                            }
                            data.position(info.offset)
                            data.limit(info.offset + info.size)
                            val frames = info.size / (2 * channels)
                            var shorts = ShortArray(frames * channels)
                            data.order(ByteOrder.nativeOrder()).asShortBuffer().get(shorts)
                            // Trim the buffer to the requested span.
                            val bufStart = info.presentationTimeUs
                            val bufEnd = bufStart + frames * 1_000_000L / rate
                            if (bufEnd > fromUs && bufStart < toUs) {
                                var skipFrames = 0
                                var keepFrames = frames
                                if (bufStart < fromUs) skipFrames = ((fromUs - bufStart) * rate / 1_000_000L).toInt().coerceIn(0, frames)
                                if (bufEnd > toUs) keepFrames = frames - ((bufEnd - toUs) * rate / 1_000_000L).toInt().coerceIn(0, frames)
                                if (keepFrames > skipFrames) {
                                    shorts = shorts.copyOfRange(skipFrames * channels, keepFrames * channels)
                                    out.addAll(resampler.feed(shorts))
                                }
                            }
                            if (bufStart >= toUs) {
                                inputDone = true
                                outputDone = true
                            }
                        }
                        c.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                    }
                }
            }
            return out.toArray()
        } finally {
            try {
                codec?.stop()
            } catch (e: Exception) {
            }
            codec?.release()
            extractor.release()
        }
    }

    /// 16-bit little-endian bytes of [pcm], for a pipe.
    fun bytes(pcm: ShortArray): ByteArray {
        val b = ByteBuffer.allocate(pcm.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        b.asShortBuffer().put(pcm)
        return b.array()
    }
}
