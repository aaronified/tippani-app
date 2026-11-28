package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MapKeyValue : KeyValue {
    val map = HashMap<String, String>()
    override fun get(key: String): String? = map[key]
    override fun put(key: String, value: String) {
        map[key] = value
    }

    override fun remove(key: String) {
        map.remove(key)
    }
}

class BookmarkQueueTest {
    @Test
    fun aSecondPressInTheSameSecondReplacesTheFirst() {
        val q = BookmarkQueue(MapKeyValue())
        q.add(PendingBookmark("item", 100, "first", 1))
        q.add(PendingBookmark("item", 100, "second", 2))
        q.add(PendingBookmark("item", 101, "other", 3))
        q.add(PendingBookmark("other-item", 100, "elsewhere", 4))
        val all = q.all()
        assertEquals(3, all.size)
        assertEquals("second", all.first { it.itemId == "item" && it.time == 100 }.title)
    }

    @Test
    fun removeDropsOnlyTheSentOne() {
        val q = BookmarkQueue(MapKeyValue())
        val a = PendingBookmark("item", 1, "a", 1)
        val b = PendingBookmark("item", 2, "b", 2)
        q.add(a)
        q.add(b)
        q.remove(a)
        assertEquals(listOf(b), q.all())
    }

    @Test
    fun theQueueSurvivesANewInstanceOverTheSameStore() {
        val kv = MapKeyValue()
        BookmarkQueue(kv).add(PendingBookmark("item", 7, "kept", 9))
        assertEquals(listOf(PendingBookmark("item", 7, "kept", 9)), BookmarkQueue(kv).all())
    }

    @Test
    fun anUnreadableQueueIsEmptyNotACrash() {
        val kv = MapKeyValue()
        kv.put("bookmarks.pending", "not json")
        assertTrue(BookmarkQueue(kv).all().isEmpty())
    }

    @Test
    fun lastBookRoundTrips() {
        val kv = MapKeyValue()
        val s = ListenStore(kv)
        val lb = LastBook(
            "i", "T", "A", null, 12.5, 100.0,
            listOf(Chapter("c", 0.0, 50.0)),
            listOf(AbsTrackInfo(0, "/api/items/i/file/1", "audio/mpeg", 0.0, 100.0)),
            "direct",
        )
        s.lastBook = lb
        assertEquals(lb, ListenStore(kv).lastBook)
    }

    @Test
    fun settingsDefaultsAndLimits() {
        val s = ListenStore(MapKeyValue())
        assertEquals(10, s.settings.jumpBackSeconds)
        s.settings = ListenSettings(jumpBackSeconds = 30, disableFade = true)
        assertEquals(30, s.settings.jumpBackSeconds)
        assertTrue(s.settings.disableFade)
    }
}
