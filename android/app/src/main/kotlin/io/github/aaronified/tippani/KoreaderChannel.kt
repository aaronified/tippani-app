package io.github.aaronified.tippani

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.DocumentsContract
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// What the phone does for KOReader (lib/koreader/ is the Dart half, ADR-0099):
///  - opens a downloaded book in KOReader with a VIEW intent on a content:// address and a read grant, so KOReader needs
///    no storage permission of its own and the file never leaves the app's private folder;
///  - lets the reader choose a folder through Android's own folder picker, keeps the permission to read it, and lists
///    the .json files in it (the plugin writes one per book into that folder).
/// No storage permission: Android's folder picker hands the app a grant for that one folder and nothing else.
class KoreaderChannel(private val activity: Activity) {
    companion object {
        const val NAME = "io.github.aaronified.tippani/koreader"
        const val PACKAGE = "org.koreader.launcher"
        const val READEST = "com.bilingify.readest"
        private const val PICK_FOLDER = 4712

        /// A sidecar is a book's notes and place as text; one this large is not one, and is passed over.
        private const val MAX_SIDECAR_BYTES = 4 * 1024 * 1024
        private const val MAX_SIDECARS = 5000

        /// The type KOReader's own intent filters list for each extension; Android's table lacks several of them.
        fun mimeOf(extension: String): String = when (val e = extension.lowercase()) {
            "epub" -> "application/epub+zip"
            "pdf" -> "application/pdf"
            "mobi", "prc" -> "application/x-mobipocket-ebook"
            "azw", "azw3" -> "application/vnd.amazon.ebook"
            "fb2" -> "application/x-fictionbook+xml"
            "cbz" -> "application/vnd.comicbook+zip"
            "djvu", "djv" -> "image/vnd.djvu"
            else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(e) ?: "application/octet-stream"
        }
    }

    private var pendingPick: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "installed" -> result.success(installed(call.argument<String>("package") ?: PACKAGE))
                "open" -> result.success(
                    open(call.argument<String>("path") ?: "", call.argument<String>("package") ?: PACKAGE),
                )
                "pickFolder" -> pickFolder(result)
                "readFolder" -> readFolder(call.argument<String>("uri") ?: "", result)
                "forgetFolder" -> {
                    forget(call.argument<String>("uri") ?: "")
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun installed(pkg: String): Boolean = try {
        activity.packageManager.getPackageInfo(pkg, 0)
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    /// "opened", "notInstalled" or "failed". The file must sit under the app's book folder: a path from Dart can never
    /// hand KOReader anything else of the app's.
    private fun open(path: String, pkg: String): String {
        // Only the two readers the app offers: a package name from Dart can never aim a book at any other app.
        if (pkg != PACKAGE && pkg != READEST) return "failed"
        if (!installed(pkg)) return "notInstalled"
        val file = File(path)
        val root = File(activity.filesDir, "book_files").canonicalPath + File.separator
        if (!file.isFile || !file.canonicalPath.startsWith(root)) return "failed"
        val uri: Uri = try {
            FileProvider.getUriForFile(activity, "${activity.packageName}.koreader_provider", file)
        } catch (e: IllegalArgumentException) {
            return "failed"
        }
        activity.grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        fun view(type: String) = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type)
            .setPackage(pkg)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            .also { it.clipData = ClipData.newRawUri(file.name, uri) }
        return try {
            activity.startActivity(view(mimeOf(file.extension)))
            "opened"
        } catch (e: ActivityNotFoundException) {
            // KOReader is there but lists no filter for this type: ask it once more for any type
            try {
                activity.startActivity(view("*/*"))
                "opened"
            } catch (e2: ActivityNotFoundException) {
                "failed"
            } catch (e2: SecurityException) {
                "failed"
            }
        } catch (e: SecurityException) {
            "failed"
        }
    }

    private fun pickFolder(result: MethodChannel.Result) {
        pendingPick?.success(null)
        pendingPick = result
        val ask = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
        )
        try {
            activity.startActivityForResult(ask, PICK_FOLDER)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.success(null)
        }
    }

    /// Forwarded from MainActivity.onActivityResult. True when the answer was the folder question's.
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_FOLDER) return false
        val reply = pendingPick ?: return true
        pendingPick = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            reply.success(null)
            return true
        }
        try {
            activity.contentResolver.takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (e: SecurityException) {
            reply.success(null)
            return true
        }
        reply.success(mapOf("uri" to tree.toString(), "name" to folderName(tree)))
        return true
    }

    private fun folderName(tree: Uri): String {
        val doc = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        activity.contentResolver.query(doc, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) return it.getString(0) ?: "" }
        return ""
    }

    private fun forget(uri: String) {
        try {
            activity.contentResolver.releasePersistableUriPermission(
                Uri.parse(uri),
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (e: Exception) {
            // already gone: nothing to give back
        }
    }

    /// Every .json file in the chosen folder, name and bytes, read off the main thread. An error "unreadable" when the
    /// grant is gone (the folder was deleted or the permission revoked), so the screen can ask for the folder again.
    private fun readFolder(uri: String, result: MethodChannel.Result) {
        Thread {
            val answer: Any? = try {
                val tree = Uri.parse(uri)
                val children = DocumentsContract.buildChildDocumentsUriUsingTree(
                    tree,
                    DocumentsContract.getTreeDocumentId(tree),
                )
                val out = ArrayList<Map<String, Any>>()
                val cursor = activity.contentResolver.query(
                    children,
                    arrayOf(
                        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                        DocumentsContract.Document.COLUMN_SIZE,
                    ),
                    null,
                    null,
                    null,
                ) ?: throw IllegalStateException("no listing")
                cursor.use {
                    while (it.moveToNext() && out.size < MAX_SIDECARS) {
                        val name = it.getString(1) ?: continue
                        if (!name.endsWith(".json", ignoreCase = true)) continue
                        if (!it.isNull(2) && it.getLong(2) > MAX_SIDECAR_BYTES) continue
                        val doc = DocumentsContract.buildDocumentUriUsingTree(tree, it.getString(0))
                        val bytes = activity.contentResolver.openInputStream(doc)?.use { s -> s.readBytes() } ?: continue
                        out.add(mapOf("name" to name, "bytes" to bytes))
                    }
                }
                out
            } catch (e: Exception) {
                e
            }
            activity.runOnUiThread {
                if (answer is Exception) {
                    result.error("unreadable", answer.message, null)
                } else {
                    result.success(answer)
                }
            }
        }.start()
    }
}
