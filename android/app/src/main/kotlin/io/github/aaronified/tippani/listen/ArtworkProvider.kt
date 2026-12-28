package io.github.aaronified.tippani.listen

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.ParcelFileDescriptor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import java.io.File
import java.io.FileNotFoundException

/// Hands Android Auto the poster of a book, as a small picture it can open: the book that is playing and the rows of the
/// browse tree.
///
/// Android Auto does not show a poster that is a file path in this app's private folder, or a web address it cannot
/// sign in to. A content address that this app serves itself works, which is how Google's own media samples do it. The
/// picture is made at most [PosterSize.MAX] pixels on its long side and kept in the cache folder. Where it comes from,
/// and which books may be fetched from the server, is [PosterLookup]'s. Read only, covers only, by book id.
class ArtworkProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun getType(uri: Uri): String = "image/jpeg"

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw FileNotFoundException("read only")
        val ctx = context ?: throw FileNotFoundException("no context")
        val id = itemIdOf(uri) ?: throw FileNotFoundException("not a poster address")
        val file = small(ctx, id) ?: throw FileNotFoundException("no poster for this book")
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, selectionArgs: Array<String>?, sortOrder: String?): Cursor? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<String>?): Int = 0
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<String>?): Int = 0

    companion object {
        fun authority(context: Context) = "${context.packageName}.artwork"

        /// The address of a book's poster for Android Auto.
        fun uri(context: Context, itemId: String): Uri =
            Uri.Builder().scheme("content").authority(authority(context)).appendPath("cover").appendPath(itemId).build()

        /// The book id in a poster address, or null for anything else (so no path can climb out of the folders).
        fun itemIdOf(uri: Uri): String? {
            val seg = uri.pathSegments
            if (seg.size != 2 || seg[0] != "cover") return null
            return seg[1].takeIf { PosterId.valid(it) }
        }

        /// The small picture of a book's poster, made if it is not there yet, or null when there is none to give.
        internal fun small(ctx: Context, itemId: String): File? = PosterLookup(
            dir = File(ctx.cacheDir, "artwork"),
            kept = { Posters.of(ctx, it) },
            playing = { ListenGraph.store(ctx).lastBook?.itemId },
            keepPlaying = { id ->
                try {
                    runBlocking(Dispatchers.IO) { withTimeout(8_000) { withContext(Dispatchers.IO) { ContinueCache.refresh(ctx, id) } } }
                } catch (e: Exception) {
                    // no poster this time; the player asks again the next time it shows the item
                }
            },
            listed = { ListedBooks.shared.has(it) },
            transport = {
                val net = ListenGraph.net(ctx)
                // A process that has browsed nothing yet has made no choice of server, and has no address to ask.
                runBlocking(Dispatchers.IO) { net.viaGateway() }
                OkHttpTransport(PosterLookup.bounded(net.streamClient())) { net.serverUrl() }
            },
            shrink = ::shrink,
        ).small(itemId)

        private fun shrink(source: File, out: File): Boolean {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(source.path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return false
            val opts = BitmapFactory.Options().apply { inSampleSize = PosterSize.sampleSize(bounds.outWidth, bounds.outHeight) }
            val decoded = BitmapFactory.decodeFile(source.path, opts) ?: return false
            val (w, h) = PosterSize.fit(decoded.width, decoded.height)
            val scaled = if (w == decoded.width && h == decoded.height) decoded else Bitmap.createScaledBitmap(decoded, w, h, true)
            out.outputStream().use { scaled.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            if (scaled !== decoded) scaled.recycle()
            decoded.recycle()
            return true
        }
    }
}
