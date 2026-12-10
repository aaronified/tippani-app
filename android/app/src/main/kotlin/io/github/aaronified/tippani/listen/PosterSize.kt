package io.github.aaronified.tippani.listen

import kotlin.math.max
import kotlin.math.roundToInt

/// How big a poster is handed to Android Auto. Pure, so the size choice is tested without Android.
///
/// Android Auto's small player passes the picture through a binder transaction and has little room for it, and the full
/// cover Audiobookshelf holds can be several megabytes. A picture of at most [MAX] pixels on its long side is a few
/// tens of kilobytes and is plenty for a thumbnail in a car.
object PosterSize {
    const val MAX = 512

    /// The power of two to decode with (BitmapFactory's inSampleSize): the largest that still leaves the long side at
    /// least [limit], so the final scale down is a small one done with a good filter.
    fun sampleSize(width: Int, height: Int, limit: Int = MAX): Int {
        val longSide = max(width, height)
        var sample = 1
        while (longSide / (sample * 2) >= limit) sample *= 2
        return sample
    }

    /// The size to draw at: the long side at most [limit], the shape kept, never larger than the original.
    fun fit(width: Int, height: Int, limit: Int = MAX): Pair<Int, Int> {
        val longSide = max(width, height)
        if (longSide <= limit || longSide <= 0) return width to height
        val k = limit.toDouble() / longSide
        return max(1, (width * k).roundToInt()) to max(1, (height * k).roundToInt())
    }
}

/// What a book id may look like in a poster address: letters, digits, underscore and dash, so nothing in it can name
/// another folder.
object PosterId {
    private val ID = Regex("[A-Za-z0-9_-]{1,80}")

    fun valid(id: String): Boolean = ID.matches(id)
}
