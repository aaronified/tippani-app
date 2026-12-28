package io.github.aaronified.tippani.listen

import okhttp3.OkHttpClient
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/// The books whose rows the car has been handed, and so the only ones whose posters [ArtworkProvider] may fetch: the
/// provider is open to other apps, and an id it is merely asked for must not make this phone call the server. Kept for
/// the life of the process, which is the service's and the provider's.
class ListedBooks {
    private val ids: MutableSet<String> = ConcurrentHashMap.newKeySet<String>()

    /// The poster address for a row of [itemId], which counts as listing it. Null for an id no address may carry.
    fun address(authority: String, itemId: String): String? {
        if (!PosterId.valid(itemId)) return null
        ids.add(itemId)
        return "content://$authority/cover/$itemId"
    }

    fun has(itemId: String): Boolean = itemId in ids

    companion object {
        val shared = ListedBooks()
    }
}

/// Where a poster for a car's row comes from, with no Android types so a JVM test runs it. In order: the poster the phone
/// keeps ([kept], which is [Posters]); for the book being continued, the same after [keepPlaying]; the small copy already
/// in [dir]; and, for a [listed] book only, a fetch into [dir]. A fetch writes nowhere else, so the poster kept for
/// continuing is never replaced by a book that was only scrolled past.
class PosterLookup(
    private val dir: File,
    private val kept: (String) -> File?,
    private val playing: () -> String?,
    private val keepPlaying: (String) -> Unit,
    private val listed: (String) -> Boolean,
    private val transport: () -> DownloadTransport,
    /// Writes a small copy of the picture at `source` into `out`; false when it is not a picture.
    private val shrink: (source: File, out: File) -> Boolean,
) {
    fun small(itemId: String): File? {
        if (!PosterId.valid(itemId)) return null
        var source = kept(itemId)
        if (source == null && playing() == itemId) {
            keepPlaying(itemId)
            source = kept(itemId)
        }
        dir.mkdirs()
        val out = File(dir, "$itemId.jpg")
        val held = out.isFile && out.length() > 0
        return when {
            source != null -> if (held && out.lastModified() >= source.lastModified()) out else made(source, out)
            held -> out
            listed(itemId) -> fetch(itemId, out)
            else -> null
        }
    }

    /// A car opens many posters at once, so every writer has files of its own and only a whole picture takes the name.
    private fun made(source: File, out: File): File? {
        val part = File.createTempFile("poster", ".part", dir)
        return try {
            if (shrink(source, part) && part.length() > 0 && part.renameTo(out)) out else null
        } finally {
            part.delete()
        }
    }

    private fun fetch(itemId: String, out: File): File? {
        val raw = File.createTempFile("poster", ".raw", dir)
        return try {
            transport().get("/api/items/$itemId/cover?width=400&format=webp", 0).use { r ->
                val body = r.body
                if (r.status != 200 || body == null) return null
                raw.outputStream().use { body.copyTo(it) }
            }
            made(raw, out)
        } catch (e: Exception) {
            // Offline, signed out or too slow: the car shows no picture and may ask again.
            null
        } finally {
            raw.delete()
        }
    }

    companion object {
        /// The longest one cover may take: the car is waiting on the other side.
        const val FETCH_MS = 8_000L

        /// [client], with a limit on the whole call.
        fun bounded(client: OkHttpClient, callMs: Long = FETCH_MS): OkHttpClient = client.newBuilder()
            .connectTimeout(3, TimeUnit.SECONDS)
            .callTimeout(callMs, TimeUnit.MILLISECONDS)
            .build()
    }
}
