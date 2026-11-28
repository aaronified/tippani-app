package io.github.aaronified.tippani.listen

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest

/// The last good listings, in memory and on disk, so a phone with no network can still fill the car screen.
///
/// An entry is a list of [Node]s under a key. [fresh] answers from memory while an entry is younger than the
/// time to live, which also stops a paged browse from asking the server once per page. [stale] answers with
/// whatever is held, in memory first and then on disk, however old it is. The age is never shown.
///
/// [dir] may be null (memory only). Disk errors are swallowed: a cache that cannot write is just a cache
/// that remembers less.
class BrowseCache(
    private val dir: File?,
    private val now: () -> Long = System::currentTimeMillis,
    private val ttlMs: Long = 30_000,
    private val maxMemory: Int = 64,
) {
    private class Entry(val at: Long, val nodes: List<Node>)

    private val memory = object : LinkedHashMap<String, Entry>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Entry>?) = size > maxMemory
    }

    @Synchronized
    fun fresh(key: String): List<Node>? {
        val e = memory[key] ?: return null
        return if (now() - e.at <= ttlMs) e.nodes else null
    }

    @Synchronized
    fun stale(key: String): List<Node>? {
        memory[key]?.let { return it.nodes }
        val nodes = readDisk(key) ?: return null
        memory[key] = Entry(now(), nodes)
        return nodes
    }

    @Synchronized
    fun put(key: String, nodes: List<Node>, persist: Boolean = true) {
        memory[key] = Entry(now(), nodes)
        if (persist) writeDisk(key, nodes)
    }

    /// Forgets everything held in memory (a test uses this to prove the disk copy answers).
    @Synchronized
    fun dropMemory() {
        memory.clear()
    }

    private fun file(key: String): File? {
        val d = dir ?: return null
        val hex = MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).joinToString("") { "%02x".format(it) }
        return File(d, "$hex.json")
    }

    private fun writeDisk(key: String, nodes: List<Node>) {
        try {
            val f = file(key) ?: return
            f.parentFile?.mkdirs()
            val a = JSONArray()
            nodes.forEach { a.put(it.toJson()) }
            val tmp = File(f.parentFile, f.name + ".tmp")
            tmp.writeText(JSONObject().put("nodes", a).toString())
            if (!tmp.renameTo(f)) {
                f.delete()
                tmp.renameTo(f)
            }
        } catch (e: Exception) {
            // See the class note.
        }
    }

    private fun readDisk(key: String): List<Node>? = try {
        val f = file(key)
        if (f == null || !f.isFile) {
            null
        } else {
            val a = JSONObject(f.readText()).getJSONArray("nodes")
            (0 until a.length()).map { Node.fromJson(a.getJSONObject(it)) }
        }
    } catch (e: Exception) {
        null
    }
}
