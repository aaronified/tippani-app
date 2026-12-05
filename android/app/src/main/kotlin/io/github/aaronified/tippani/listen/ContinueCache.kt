package io.github.aaronified.tippani.listen

import android.content.Context
import java.io.File
import org.json.JSONObject

/// The poster and details of the one book being continued, kept on the phone so the widget and the Continue row
/// show them with no network. Only the latest book is kept; a downloaded book keeps its own in its download.
object ContinueCache {
    private const val DIR = "listen/continue"
    private const val KEY = "continueDetails"
    private const val COVER = "cover.jpg"

    private fun dir(context: Context, itemId: String) =
        File(File(context.filesDir, DIR), itemId.filter { it.isLetterOrDigit() || it == '-' || it == '_' })

    fun coverFile(context: Context, itemId: String): File? =
        File(dir(context, itemId), COVER).takeIf { it.isFile && it.length() > 0 }

    /// The details saved for [itemId], or null when they are for another book or not saved yet.
    fun details(context: Context, itemId: String): Details? {
        val j = runCatching { JSONObject(ListenGraph.store(context).kv.get(KEY) ?: return null) }.getOrNull() ?: return null
        if (j.optString("itemId") != itemId) return null
        return Details(j.optString("narrator"), j.optString("series"), j.optString("description"), j.optString("year"))
    }

    /// Keeps [itemId]'s poster and details and drops any other book's. Needs the server; a failure leaves what is there.
    suspend fun refresh(context: Context, itemId: String) {
        val app = context.applicationContext
        val root = File(app.filesDir, DIR)
        root.listFiles()?.filter { it.name != dir(app, itemId).name }?.forEach { it.deleteRecursively() }
        val net = ListenGraph.net(app)
        val kv = ListenGraph.store(app).kv
        if (details(app, itemId) == null) {
            val d = DownloadPlan.parse(itemId, net.expandedItem(itemId)).details
            kv.put(
                KEY,
                JSONObject().put("itemId", itemId).put("narrator", d.narrator).put("series", d.series)
                    .put("description", d.description).put("year", d.year).toString(),
            )
        }
        if (coverFile(app, itemId) != null) return
        val dest = File(dir(app, itemId), COVER).also { it.parentFile?.mkdirs() }
        val part = File(dest.path + ".part")
        OkHttpTransport(net.streamClient()) { net.serverUrl() }.get("/api/items/$itemId/cover", 0).use { r ->
            if (r.status != 200) return
            val body = r.body ?: return
            part.outputStream().use { o -> body.copyTo(o) }
        }
        if (part.length() > 0) part.renameTo(dest) else part.delete()
    }
}
