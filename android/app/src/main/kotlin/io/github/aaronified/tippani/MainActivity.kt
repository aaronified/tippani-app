package io.github.aaronified.tippani

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import android.view.WindowManager
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import io.github.aaronified.tippani.listen.ListenChannel
import io.github.aaronified.tippani.listen.ListenGraph
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

/// The app's own files, one channel (lib/harness/files.dart is the Dart half):
///  - backups, kept in the app's private storage, where they survive an update;
///  - a copy of a backup in the Downloads folder, where it survives anything, uninstalling included. It
///    goes through MediaStore, which needs no storage permission from Android 10 on;
///  - the log, in a folder of its own apart from the backups (which are pruned by age);
///  - the downloaded update and the opening of Android's installer on it.
/// No plugin and no permission beyond the manifest's INTERNET.
class MainActivity : FlutterActivity() {
    /// The reply owed to a pending notification-permission question (Android 13 and later).
    private var notifyReply: MethodChannel.Result? = null

    /// Asks for permission to show notifications, once, when a book first plays. Playback and Android Auto work
    /// without it; only the notification is hidden. Answers true when it is granted (or not needed).
    private fun askForNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        notifyReply?.success(false)
        notifyReply = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4711)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4711) {
            notifyReply?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            notifyReply = null
        }
    }

    private val koreader = KoreaderChannel(this)

    /// See [KeyboardInsets]. Null before Android 11, where Flutter does not follow the keyboard's animation.
    private var keyboard: KeyboardInsets? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) keyboard = watchKeyboard(findViewById(android.R.id.content))
    }

    override fun onPostResume() {
        super.onPostResume()
        keyboard?.cameBack()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) keyboard?.cameBack()
    }

    /// Hears the keyboard's animations on [content], the parent of Flutter's view. Flutter has its own animation
    /// callback and insets listener on its view, and setting one there would take theirs away. The dispatch mode lets
    /// the animation go on down to it.
    @RequiresApi(Build.VERSION_CODES.R)
    private fun watchKeyboard(content: View): KeyboardInsets {
        val watch = KeyboardInsets(WindowInsets.Type.ime(), { content.post(it) }, { content.requestApplyInsets() })
        content.setWindowInsetsAnimationCallback(
            object : WindowInsetsAnimation.Callback(WindowInsetsAnimation.Callback.DISPATCH_MODE_CONTINUE_ON_SUBTREE) {
                override fun onProgress(insets: WindowInsets, running: MutableList<WindowInsetsAnimation>): WindowInsets = insets

                override fun onEnd(animation: WindowInsetsAnimation) = watch.animationEnded(animation.typeMask)
            },
        )
        return watch
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!koreader.onActivityResult(requestCode, resultCode, data)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        koreader.register(flutterEngine.dartExecutor.binaryMessenger)
        // an Audiobookshelf sign-in kept by an earlier version is not used any more (ADR-0059)
        AbsVault.of(applicationContext).forgetAudiobookshelfSignIns()
        ListenChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        TippaniServer.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext) {
            ListenGraph.serverChanged(applicationContext)
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.aaronified.tippani/permissions",
        ).setMethodCallHandler { call, result ->
            if (call.method == "notifications") askForNotifications(result) else result.notImplemented()
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.aaronified.tippani/reader",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "keepAwake" -> {
                    if (call.argument<Boolean>("on") == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
                "translate" -> result.success(translate(call.argument<String>("text") ?: ""))
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.aaronified.tippani/transfers",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val go = Intent(this, TransferService::class.java)
                        .putExtra(TransferService.EXTRA_LABEL, call.argument<String>("label") ?: "Downloading")
                    try {
                        startForegroundService(go)
                        result.success(true)
                    } catch (e: Exception) {
                        // a phone that refuses a background start leaves the download running while the app is in front
                        result.success(false)
                    }
                }
                "stop" -> {
                    stopService(Intent(this, TransferService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.aaronified.tippani/files",
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "saveToDownloads" -> result.success(
                        saveToDownloads(
                            call.argument<String>("name")!!,
                            call.argument<ByteArray>("bytes")!!,
                            call.argument<String>("mime") ?: "application/json",
                        ),
                    )
                    "writeInternal" -> {
                        File(backupsDir(), safe(call.argument<String>("name")!!))
                            .writeBytes(call.argument<ByteArray>("bytes")!!)
                        result.success(true)
                    }
                    "listInternal" -> result.success(
                        backupsDir().listFiles()
                            ?.filter { it.isFile }
                            ?.sortedByDescending { it.lastModified() }
                            ?.map { it.name } ?: emptyList<String>(),
                    )
                    "readInternal" -> {
                        val f = File(backupsDir(), safe(call.argument<String>("name")!!))
                        result.success(if (f.isFile) f.readBytes() else null)
                    }
                    "deleteInternal" -> {
                        File(backupsDir(), safe(call.argument<String>("name")!!)).delete()
                        result.success(true)
                    }
                    "writeLog" -> {
                        File(logsDir(), safe(call.argument<String>("name")!!))
                            .writeBytes(call.argument<ByteArray>("bytes")!!)
                        result.success(true)
                    }
                    "readLog" -> {
                        val f = File(logsDir(), safe(call.argument<String>("name")!!))
                        result.success(if (f.isFile) f.readBytes() else null)
                    }
                    "copyImage" -> result.success(
                        copyImage(
                            call.argument<String>("name") ?: "quote.png",
                            call.argument<ByteArray>("bytes")!!,
                        ),
                    )
                    "keptApk" -> result.success(keptApk(call.argument<String>("name")!!))
                    "installApk" -> result.success(installApk(call.argument<String>("name")!!))
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("files", e.message, null)
            }
        }
    }

    /// Hands text to the phone's own translation service through Android's text-processing intent, the same door
    /// the system text menu uses; the person picks the app when more than one answers. False when none does.
    private fun translate(text: String): Boolean {
        if (text.isBlank()) return false
        val send = Intent(Intent.ACTION_PROCESS_TEXT)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_PROCESS_TEXT, text)
            .putExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, true)
        return try {
            startActivity(Intent.createChooser(send, null))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    /// The update downloaded by ota_update: files/ota_update/<name>.
    private fun apkFile(name: String): File = File(File(filesDir, "ota_update"), safe(name))

    /// The size and SHA-256 of a kept update, or null when there is none, so the app can open the
    /// installer on it again instead of downloading it twice.
    private fun keptApk(name: String): Map<String, Any>? {
        val f = apkFile(name)
        if (!f.isFile || f.length() <= 0) return null
        val digest = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        return mapOf(
            "size" to f.length(),
            "sha256" to digest.digest().joinToString("") { "%02x".format(it) },
        )
    }

    /// Opens Android's installer on a kept update, through ota_update's FileProvider (declared in the
    /// manifest). True if the installer opened.
    private fun installApk(name: String): Boolean {
        val f = apkFile(name)
        if (!f.isFile) return false
        val uri: Uri = try {
            FileProvider.getUriForFile(this, "$packageName.ota_update_provider", f)
        } catch (e: IllegalArgumentException) {
            return false
        }
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return try {
            startActivity(view)
            true
        } catch (e: ActivityNotFoundException) {
            false
        } catch (e: SecurityException) {
            false
        }
    }

    /// Puts a picture on the clipboard, so it can be pasted into a chat or a note. The clipboard holds a link to
    /// a file, not the picture itself, so the PNG is written to the app's cache (clip/) and handed out through
    /// ClipFileProvider, which lets whatever app pastes it read that one file. True when it was copied.
    private fun copyImage(name: String, bytes: ByteArray): Boolean {
        val dir = File(cacheDir, "clip").also { it.mkdirs() }
        // one picture at a time: an earlier copy is of no use once this one is on the clipboard
        dir.listFiles()?.forEach { it.delete() }
        val f = File(dir, safe(name))
        f.writeBytes(bytes)
        val uri: Uri = try {
            FileProvider.getUriForFile(this, "$packageName.clip_provider", f)
        } catch (e: IllegalArgumentException) {
            return false
        }
        val clip = ClipData.newUri(contentResolver, "Quote", uri)
        (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(clip)
        return true
    }

    private fun backupsDir(): File = File(filesDir, "backups").also { it.mkdirs() }

    private fun logsDir(): File = File(filesDir, "logs").also { it.mkdirs() }

    /// A file name with no path in it, so a name from Dart can never reach outside its folder.
    private fun safe(name: String): String = File(name).name

    /// Saves [bytes] as [name] in the Downloads folder, replacing an earlier copy of the same name that
    /// this app made. Returns the name it was saved as, or null before Android 10 (which would need a
    /// storage permission).
    private fun saveToDownloads(name: String, bytes: ByteArray, mime: String): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val resolver = contentResolver
        val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
        resolver.query(
            collection,
            arrayOf(MediaStore.Downloads._ID),
            "${MediaStore.Downloads.DISPLAY_NAME} = ?",
            arrayOf(name),
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                try {
                    resolver.delete(ContentUris.withAppendedId(collection, cursor.getLong(0)), null, null)
                } catch (_: Exception) {
                    // a file of another install: it is left, and ours is renamed
                }
            }
        }
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, mime)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(collection, values) ?: return null
        resolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return null
        values.clear()
        values.put(MediaStore.Downloads.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
        return name
    }
}
