package io.github.aaronified.tippani.listen.clips

import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File
import kotlin.math.max

/// The bookmark half of the Flutter channel. The calls are on the player's MethodChannel (`ListenChannel`); the
/// rows are a second EventChannel, `listen_bookmarks`, which sends the full list on every change. The contract
/// is in lib/listen/README.md. Nothing here logs a transcript, a path or an argument.
object ClipChannel {
    const val EVENTS = "io.github.aaronified.tippani/listen_bookmarks"

    /// Main thread, so the recogniser the Speech check test starts is created where it must be and the reply is sent there.
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    fun register(messenger: BinaryMessenger, app: Context) {
        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                BookmarkHub.setSink(events)
                events?.success(ClipGraph.store(app).snapshot())
            }

            override fun onCancel(arguments: Any?) {
                BookmarkHub.setSink(null)
            }
        })
        // A kill can leave clips waiting; ask for the job again whenever the app starts.
        TranscriptionJobs.schedule(app)
    }

    /// Opens the phone's voice input settings (where the speech model for a language is downloaded), or the language
    /// settings when the phone has no such page. False when neither would open.
    private fun openVoiceSettings(app: Context): Boolean {
        for (action in listOf(Settings.ACTION_VOICE_INPUT_SETTINGS, Settings.ACTION_LOCALE_SETTINGS)) {
            try {
                app.startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
                // no such page on this phone: try the next
            }
        }
        return false
    }

    /// Opens Android's page for this app, where Permissions holds the microphone switch. Android has no link to
    /// that one switch. False when the page would not open.
    private fun openAppSettings(app: Context): Boolean = try {
        app.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", app.packageName, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        true
    } catch (e: Exception) {
        false
    }

    private var clipPlayer: android.media.MediaPlayer? = null
    private val clipHandler = android.os.Handler(android.os.Looper.getMainLooper())

    private fun stopClip() {
        clipHandler.removeCallbacksAndMessages(null)
        clipPlayer?.let {
            try {
                it.stop()
            } catch (e: Exception) {
                // not started: nothing to stop
            }
            it.release()
        }
        clipPlayer = null
    }

    /// Stops [player] once it has played up to [endMs] ([ClipStop]).
    private fun watchClip(player: android.media.MediaPlayer, endMs: Int, lengthMs: Long, startedAt: Long) {
        val position = try {
            player.currentPosition
        } catch (e: IllegalStateException) {
            endMs
        }
        val wait = ClipStop.nextLook(position, endMs, SystemClock.elapsedRealtime() - startedAt, lengthMs)
        if (wait == null) stopClip() else clipHandler.postDelayed({ watchClip(player, endMs, lengthMs, startedAt) }, wait)
    }

    /// Plays [from] to [to] (seconds in the whole book) of the clip kept for [row], so a reader can hear whether the words
    /// under it are right. False when the clip is not there or cannot be played.
    private fun playClip(row: BookmarkRow, from: Double, to: Double): Boolean {
        val path = row.clipPath ?: return false
        val base = row.clipStart ?: return false
        if (!File(path).isFile) return false
        stopClip()
        val player = android.media.MediaPlayer()
        return try {
            player.setDataSource(path)
            player.prepare()
            val startMs = ((from - base).coerceAtLeast(0.0) * 1000).toInt()
            val endMs = max(((to - base) * 1000).toInt(), startMs + 500)
            player.seekTo(startMs)
            player.setOnCompletionListener { stopClip() }
            player.start()
            clipPlayer = player
            watchClip(player, endMs, (endMs - startMs).toLong(), SystemClock.elapsedRealtime())
            true
        } catch (e: Exception) {
            player.release()
            false
        }
    }

    /// Returns false when [call] is not a bookmark call.
    fun handle(app: Context, call: MethodCall, result: MethodChannel.Result): Boolean {
        val rows = ClipGraph.store(app)
        when (call.method) {
            "bookmarks" -> {
                val state = call.argument<String>("state")?.let { code -> BookmarkState.values().firstOrNull { it.code == code } }
                if (call.argument<String>("state") != null && state == null) {
                    result.error("bad_args", "unknown state", null)
                } else {
                    result.success(rows.snapshot(state))
                }
            }
            "transcribePending" -> TranscriptionHub.run(app, null) { result.success(it.toMap()) }
            "transcribeNow" -> {
                val uuid = call.argument<String>("uuid")
                if (uuid.isNullOrBlank()) return result.error("bad_args", "uuid is required", null).let { true }
                if (rows.get(uuid) == null) return result.error("not_found", "no such bookmark", null).let { true }
                TranscriptionHub.run(app, uuid) { result.success(it.toMap()) }
            }
            "markQueued" -> {
                val uuid = call.argument<String>("uuid")
                if (uuid.isNullOrBlank()) return result.error("bad_args", "uuid is required", null).let { true }
                val row = rows.get(uuid) ?: return result.error("not_found", "no such bookmark", null).let { true }
                if (row.transcript == null) return result.error("no_transcript", "nothing to queue", null).let { true }
                rows.update(uuid) { it.copy(state = BookmarkState.QUEUED) }
                result.success(true)
            }
            "setPortion" -> {
                val uuid = call.argument<String>("uuid")
                if (uuid.isNullOrBlank()) return result.error("bad_args", "uuid is required", null).let { true }
                val start = call.argument<Double>("start")
                val end = call.argument<Double>("end")
                if (start == null || end == null || end < start) return result.error("bad_args", "start and end are required", null).let { true }
                if (rows.get(uuid) == null) return result.error("not_found", "no such bookmark", null).let { true }
                // `moved`: the Audiobookshelf bookmark was moved to the portion's start and titled there, so the title step must
                // not send one to the press time (which would bring that bookmark back).
                val moved = call.argument<Boolean>("moved") == true
                rows.update(uuid) { it.copy(portionStart = start, portionEnd = end, titleSent = it.titleSent || moved) }
                result.success(true)
            }
            "setTranscript" -> {
                val uuid = call.argument<String>("uuid")
                if (uuid.isNullOrBlank()) return result.error("bad_args", "uuid is required", null).let { true }
                val texts = call.argument<List<String>>("texts")
                val whole = call.argument<String>("transcript")
                if (rows.get(uuid) == null) return result.error("not_found", "no such bookmark", null).let { true }
                if (texts == null && whole == null) return result.error("bad_args", "texts or transcript is required", null).let { true }
                // With no words left the clip waits for the phone to make them again, so the job is asked for.
                if (rows.setWords(uuid, texts, whole)?.transcript == null) TranscriptionJobs.schedule(app)
                result.success(true)
            }
            "setSpeakerName" -> {
                val uuid = call.argument<String>("uuid")
                val speaker = call.argument<String>("speaker")
                if (uuid.isNullOrBlank() || speaker.isNullOrBlank()) return result.error("bad_args", "uuid and speaker are required", null).let { true }
                if (rows.get(uuid) == null) return result.error("not_found", "no such bookmark", null).let { true }
                val name = call.argument<String>("name")
                rows.update(uuid) { it.copy(speakerNames = SpeakerNames.with(it.speakerNames, speaker, name)) }
                result.success(true)
            }
            "playClip" -> {
                val uuid = call.argument<String>("uuid")
                if (uuid.isNullOrBlank()) return result.error("bad_args", "uuid is required", null).let { true }
                val from = call.argument<Double>("from")
                val to = call.argument<Double>("to")
                if (from == null || to == null) return result.error("bad_args", "from and to are required", null).let { true }
                val row = rows.get(uuid) ?: return result.error("not_found", "no such bookmark", null).let { true }
                result.success(playClip(row, from, to))
            }
            "stopClip" -> {
                stopClip()
                result.success(true)
            }
            "deleteClip" -> {
                val uuid = call.argument<String>("uuid")
                if (uuid.isNullOrBlank()) return result.error("bad_args", "uuid is required", null).let { true }
                // The row goes with the clip and the words. The ABS bookmark stays, and a press still waiting in the
                // send queue is still sent.
                ClipGraph.recorder?.cancel(uuid)
                val gone = rows.remove(uuid)
                gone?.clipPath?.let { File(it).delete() }
                File(ClipGraph.clipFile(app, uuid).path + ".part").delete()
                result.success(true)
            }
            "speechAvailability" -> result.success(speechAvailable(app).code)
            "openVoiceSettings" -> result.success(openVoiceSettings(app))
            "openAppSettings" -> result.success(openAppSettings(app))
            "speechStatus" -> SpeechCheck.status(app, call.argument<String>("language")) { result.success(it) }
            "speechTest" -> {
                val online = call.argument<String>("route") == "online"
                scope.launch { result.success(SpeechCheck.test(app, online)) }
            }
            "speechModelStorage" -> {
                val dir = ClipGraph.modelsDir(app)
                dir.mkdirs()
                result.success(mapOf("dir" to dir.path, "freeBytes" to dir.usableSpace))
            }
            "ownSpeechTest" -> scope.launch { result.success(SpeechCheck.testOwn(app)) }
            else -> return false
        }
        return true
    }
}
