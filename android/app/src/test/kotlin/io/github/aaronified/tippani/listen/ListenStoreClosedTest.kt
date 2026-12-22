package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// The flag that says the reader closed the player (ADR-0081): kept on the phone, off until a close, off again when a
/// book is started on purpose, and apart from the last book, which is kept either way for the Continue tile.
class ListenStoreClosedTest {
    private val lastBook = LastBook("li-1", "Title", "Author", "", 120.0, 3600.0, emptyList(), emptyList(), "local")

    @Test
    fun aNewStoreIsNotClosed() {
        assertFalse(ListenStore(MapKeyValue()).closed)
    }

    @Test
    fun closingIsRememberedAndStartingABookClearsIt() {
        val kv = MapKeyValue()
        val a = ListenStore(kv)
        a.closed = true
        // a second store over the same file, as after the app is opened again
        assertTrue(ListenStore(kv).closed)
        a.closed = false
        assertFalse(ListenStore(kv).closed)
        assertEquals(null, kv.get("closed"))
    }

    @Test
    fun closingKeepsTheLastBookAndItsPosition() {
        val store = ListenStore(MapKeyValue())
        store.lastBook = lastBook
        store.closed = true
        assertEquals("li-1", store.lastBook?.itemId)
        assertEquals(120.0, store.lastBook?.position ?: -1.0, 0.0)
    }
}
