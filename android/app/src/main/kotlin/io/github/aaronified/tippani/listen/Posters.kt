package io.github.aaronified.tippani.listen

import android.content.Context
import android.net.Uri
import java.io.File

/// The one place that answers "is this book's poster already on the phone". A downloaded book keeps its own; the
/// book being continued keeps one in [ContinueCache]. The widget, Android Auto, the player and the Continue row
/// all ask here, so they cannot disagree.
object Posters {
    fun of(context: Context, itemId: String): File? =
        DownloadGraph.manager(context).coverFile(itemId) ?: ContinueCache.coverFile(context, itemId)

    fun uri(context: Context, itemId: String): String? = of(context, itemId)?.let { Uri.fromFile(it).toString() }

    /// Every poster on the phone: item id to file path.
    fun all(context: Context): Map<String, String> {
        val ids = DownloadGraph.manager(context).records().map { it.itemId } + listOfNotNull(ListenGraph.store(context).lastBook?.itemId)
        return ids.distinct().mapNotNull { id -> of(context, id)?.let { id to it.absolutePath } }.toMap()
    }
}
