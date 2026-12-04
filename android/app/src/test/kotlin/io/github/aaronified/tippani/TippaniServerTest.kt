package io.github.aaronified.tippani

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// A slot that records what is on "disk", so a test can see that a clear removed the secret and not just hid it.
private class MemorySlot : SecretSlot {
    var disk: String? = null
    var writes = 0
    override fun get(): String? = disk
    override fun put(value: String) {
        disk = value
        writes++
    }

    override fun clear() {
        disk = null
    }
}

class TippaniServerTest {
    @Test
    fun setKeepsTheAddressAndTokenAcrossInstances() {
        val slot = MemorySlot()
        TippaniServer(slot).set("https://tippani.example/", "tok-1")
        val again = TippaniServer(slot).get()
        assertEquals(ServerLink("https://tippani.example", "tok-1"), again)
    }

    @Test
    fun theSecretIsNotOnDiskInThePlainAfterAClear() {
        val slot = MemorySlot()
        val s = TippaniServer(slot)
        s.set("https://tippani.example", "tok-secret")
        assertTrue(slot.disk!!.contains("tok-secret"))
        s.clear()
        assertNull(slot.disk)
        assertNull(s.get())
        // a new instance (a new process) finds nothing either
        assertNull(TippaniServer(slot).get())
    }

    @Test
    fun clearWorksBeforeAnythingWasRead() {
        val slot = MemorySlot().also { it.disk = """{"address":"https://a","token":"t"}""" }
        val s = TippaniServer(slot)
        s.clear()
        assertNull(slot.disk)
        assertNull(s.get())
    }

    @Test
    fun aTokenChangeReplacesTheOldOne() {
        val slot = MemorySlot()
        val s = TippaniServer(slot)
        s.set("https://a", "old")
        s.set("https://a", "new")
        assertEquals("new", s.get()!!.token)
        assertTrue(!slot.disk!!.contains("old"))
    }

    @Test
    fun anEmptyAddressOrTokenIsAClear() {
        val slot = MemorySlot()
        val s = TippaniServer(slot)
        s.set("https://a", "t")
        s.set("https://a", "")
        assertNull(slot.disk)
        s.set("https://a", "t")
        s.set("  ", "t")
        assertNull(slot.disk)
        assertNull(s.get())
    }

    @Test
    fun aDamagedEntryReadsAsNothing() {
        assertNull(TippaniServer(MemorySlot().also { it.disk = "not json" }).get())
        assertNull(TippaniServer(MemorySlot().also { it.disk = """{"address":"https://a"}""" }).get())
    }
}
