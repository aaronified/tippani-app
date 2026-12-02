package io.github.aaronified.tippani.trial

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Debug
import android.util.Log
import com.k2fsa.sherpa.onnx.OfflineModelConfig
import com.k2fsa.sherpa.onnx.OfflineRecognizer
import com.k2fsa.sherpa.onnx.OfflineRecognizerConfig
import com.k2fsa.sherpa.onnx.OfflineWhisperModelConfig
import com.k2fsa.sherpa.onnx.SileroVadModelConfig
import com.k2fsa.sherpa.onnx.Vad
import com.k2fsa.sherpa.onnx.VadModelConfig
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

/// TRIAL ONLY (debug source set, never in release). Run from adb:
///   adb shell am broadcast -n <pkg>/.trial.WhisperTrialReceiver -a trial.RUN --es model base.en --es wav clip6.wav --ei threads 4 --ez vad false
/// Models are in files/models/<model>/, wavs in files/wav/, the answer is written to files/out/<name>.json.
class WhisperTrialReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val model = intent.getStringExtra("model") ?: "base.en"
        val wav = intent.getStringExtra("wav") ?: "clip6.wav"
        val threads = intent.getIntExtra("threads", 2)
        val useVad = intent.getBooleanExtra("vad", false)
        val tokenTs = intent.getBooleanExtra("tokents", false)
        val tag = intent.getStringExtra("tag") ?: ""
        thread {
            val out = JSONObject()
            try {
                run(context, model, wav, threads, useVad, tokenTs, out)
            } catch (t: Throwable) {
                out.put("error", t.toString())
                Log.e(TAG, "trial failed", t)
            }
            File(context.filesDir, "out").mkdirs()
            val name = "${model}_${wav.removeSuffix(".wav")}_t${threads}_vad${useVad}_ts$tokenTs$tag"
            File(context.filesDir, "out/$name.json").writeText(out.toString())
            Log.i(TAG, "RESULT $name $out")
            pending.finish()
        }
    }

    private fun run(ctx: Context, model: String, wav: String, threads: Int, useVad: Boolean, tokenTs: Boolean, out: JSONObject) {
        val dir = File(ctx.filesDir, "models/$model")
        val m = model.substringBefore('.')
        val pcm = readWav(File(ctx.filesDir, "wav/$wav"))
        out.put("audioSeconds", pcm.size / 16000.0)

        var peak = 0L
        var stop = false
        val sampler = thread {
            while (!stop) {
                peak = maxOf(peak, Debug.MemoryInfo().also { Debug.getMemoryInfo(it) }.totalPss.toLong())
                Thread.sleep(50)
            }
        }
        val t0 = System.nanoTime()
        val config = OfflineRecognizerConfig(
            modelConfig = OfflineModelConfig(
                whisper = OfflineWhisperModelConfig(
                    encoder = "$dir/$m.en-encoder.int8.onnx",
                    decoder = "$dir/$m.en-decoder.int8.onnx",
                    language = "en",
                    task = "transcribe",
                    enableSegmentTimestamps = true,
                    enableTokenTimestamps = tokenTs,
                ),
                tokens = "$dir/$m.en-tokens.txt",
                numThreads = threads,
                debug = false,
                provider = "cpu",
            ),
        )
        val rec = OfflineRecognizer(null, config)
        out.put("loadMs", (System.nanoTime() - t0) / 1e6)

        val segs = JSONArray()
        val t1 = System.nanoTime()
        val texts = ArrayList<String>()
        fun decode(samples: FloatArray, offset: Double) {
            val s = rec.createStream()
            s.acceptWaveform(samples, 16000)
            rec.decode(s)
            val r = rec.getResult(s)
            texts.add(r.text.trim())
            val o = JSONObject()
            o.put("offset", offset)
            o.put("text", r.text)
            o.put("tokens", JSONArray(r.tokens.toList()))
            o.put("timestamps", JSONArray(r.timestamps.map { it.toDouble() }))
            o.put("durations", JSONArray(r.durations.map { it.toDouble() }))
            o.put("words", JSONArray(r.words.toList()))
            segs.put(o)
            s.release()
        }
        if (useVad) {
            val vad = Vad(null, VadModelConfig(
                sileroVadModelConfig = SileroVadModelConfig(
                    model = File(ctx.filesDir, "models/silero_vad.onnx").path,
                    threshold = 0.5f, minSilenceDuration = 0.4f, minSpeechDuration = 0.25f,
                    windowSize = 512, maxSpeechDuration = 28f,
                ),
                sampleRate = 16000, numThreads = 1, provider = "cpu",
            ))
            var i = 0
            while (i + 512 <= pcm.size) { vad.acceptWaveform(pcm.copyOfRange(i, i + 512)); i += 512 }
            vad.flush()
            var n = 0
            while (!vad.empty()) {
                val sg = vad.front(); vad.pop()
                decode(sg.samples, sg.start / 16000.0); n++
            }
            out.put("vadSegments", n)
            vad.release()
        } else {
            decode(pcm, 0.0)
        }
        out.put("decodeMs", (System.nanoTime() - t1) / 1e6)
        stop = true; sampler.join()
        out.put("peakPssKb", peak)
        out.put("text", texts.joinToString(" ").trim())
        out.put("segments", segs)
        rec.release()
    }

    private fun readWav(f: File): FloatArray {
        val b = f.readBytes()
        var p = 12
        while (p + 8 <= b.size) {
            val id = String(b, p, 4)
            val len = ByteBuffer.wrap(b, p + 4, 4).order(ByteOrder.LITTLE_ENDIAN).int
            if (id == "data") {
                val n = minOf(len, b.size - p - 8) / 2
                val bb = ByteBuffer.wrap(b, p + 8, n * 2).order(ByteOrder.LITTLE_ENDIAN)
                return FloatArray(n) { bb.short / 32768f }
            }
            p += 8 + len
        }
        error("no data chunk")
    }

    companion object { const val TAG = "WhisperTrial" }
}
