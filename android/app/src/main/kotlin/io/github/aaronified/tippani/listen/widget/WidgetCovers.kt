package io.github.aaronified.tippani.listen.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.os.Handler
import android.os.Looper
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

/// Loads the cover for the widgets off the main thread: from a local file or the item's cover address, scaled
/// to [CoverSizing.MAX_SIDE_PX], rounded, and kept in `cacheDir/widget_covers`. The ABS cover route needs no
/// token (the same as the download of a cover), so no credential is involved. A failure leaves the book icon.
object WidgetCovers {
    private const val DIR = "widget_covers"
    private const val KEEP_FILES = 20
    private const val MAX_DOWNLOAD_BYTES = 8 * 1024 * 1024
    private val io = Executors.newSingleThreadExecutor { r -> Thread(r, "widget-cover").apply { isDaemon = true } }
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var memoryUrl: String? = null

    @Volatile
    private var memoryBitmap: Bitmap? = null
    private var loadingUrl: String? = null
    private var failedUrl: String? = null

    /// The cover for [url] when it is already in memory. Otherwise null, and a load starts (once per address);
    /// [onLoaded] runs on the main thread when it is ready.
    fun get(context: Context, url: String?, onLoaded: () -> Unit): Bitmap? {
        if (url.isNullOrEmpty()) return null
        if (url == memoryUrl) return memoryBitmap
        if (url == loadingUrl || url == failedUrl) return null
        loadingUrl = url
        val app = context.applicationContext
        io.execute {
            val bmp = try {
                load(app, url)
            } catch (e: Exception) {
                null
            }
            main.post {
                loadingUrl = null
                if (bmp != null) {
                    memoryUrl = url
                    memoryBitmap = bmp
                    onLoaded()
                } else {
                    failedUrl = url
                }
            }
        }
        return null
    }

    private fun load(context: Context, url: String): Bitmap? {
        val dir = File(context.cacheDir, DIR).apply { mkdirs() }
        val cached = File(dir, hash(url) + ".png")
        if (cached.isFile) {
            BitmapFactory.decodeFile(cached.path)?.let { return it }
        }
        val raw = readBytes(url) ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val opts = BitmapFactory.Options().apply { inSampleSize = CoverSizing.sampleSize(bounds.outWidth, bounds.outHeight) }
        val decoded = BitmapFactory.decodeByteArray(raw, 0, raw.size, opts) ?: return null
        val (w, h) = CoverSizing.fit(decoded.width, decoded.height)
        val scaled = if (w == decoded.width && h == decoded.height) decoded else Bitmap.createScaledBitmap(decoded, w, h, true)
        val rounded = rounded(scaled)
        try {
            cached.outputStream().use { rounded.compress(Bitmap.CompressFormat.PNG, 100, it) }
            prune(dir)
        } catch (e: Exception) {
            // The cache is a convenience; the bitmap is still good.
        }
        return rounded
    }

    private fun readBytes(url: String): ByteArray? {
        val uri = Uri.parse(url)
        if (uri.scheme == "file") {
            val f = File(uri.path ?: return null)
            return if (f.isFile && f.length() in 1..MAX_DOWNLOAD_BYTES) f.readBytes() else null
        }
        if (uri.scheme != "http" && uri.scheme != "https") return null
        val c = URL(url).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 8000
            c.readTimeout = 8000
            if (c.responseCode != 200) return null
            val out = ByteArrayOutputStream()
            val buf = ByteArray(16 * 1024)
            c.inputStream.use { input ->
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    if (out.size() > MAX_DOWNLOAD_BYTES) return null
                }
            }
            return out.toByteArray()
        } finally {
            c.disconnect()
        }
    }

    private fun rounded(src: Bitmap): Bitmap {
        val out = Bitmap.createBitmap(src.width, src.height, Bitmap.Config.ARGB_8888)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = BitmapShader(src, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP) }
        val r = minOf(src.width, src.height) * 0.08f
        Canvas(out).drawRoundRect(RectF(0f, 0f, src.width.toFloat(), src.height.toFloat()), r, r, paint)
        return out
    }

    private fun prune(dir: File) {
        val files = dir.listFiles() ?: return
        if (files.size <= KEEP_FILES) return
        files.sortedBy { it.lastModified() }.take(files.size - KEEP_FILES).forEach { it.delete() }
    }

    private fun hash(s: String): String =
        MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
}
