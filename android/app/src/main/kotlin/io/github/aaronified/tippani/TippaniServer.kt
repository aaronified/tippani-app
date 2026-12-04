package io.github.aaronified.tippani

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/// The Tippani server's address and the app's device token, as the native side holds them (ADR-0047).
data class ServerLink(val address: String, val token: String)

/// One encrypted slot. In the app it is an entry of [AbsVault] (Keystore, AES-GCM); a test uses a map.
interface SecretSlot {
    fun get(): String?
    fun put(value: String)
    fun clear()
}

/// The player's own copy of the Tippani server address and device token, so the player service and Android Auto
/// can call the server's Audiobookshelf gateway with no Dart running. Dart sets it with `setServer` when the app
/// pairs, when the token changes and when the app starts, and clears it on every unpair, sign-out and forget.
///
/// Nothing here logs the token or the address.
class TippaniServer(private val slot: SecretSlot) {
    @Volatile
    private var loaded = false

    @Volatile
    private var link: ServerLink? = null

    @Synchronized
    fun get(): ServerLink? {
        if (!loaded) {
            link = parse(slot.get())
            loaded = true
        }
        return link
    }

    /// Keeps [address] (no trailing slash) and [token]. Either empty is a clear.
    @Synchronized
    fun set(address: String, token: String) {
        val a = address.trim().trimEnd('/')
        if (a.isEmpty() || token.isEmpty()) {
            clear()
            return
        }
        slot.put(JSONObject().put("address", a).put("token", token).toString())
        link = ServerLink(a, token)
        loaded = true
    }

    @Synchronized
    fun clear() {
        try {
            slot.clear()
        } finally {
            // gone from memory even if the disk write failed
            link = null
            loaded = true
        }
    }

    private fun parse(text: String?): ServerLink? {
        if (text.isNullOrEmpty()) return null
        return try {
            val j = JSONObject(text)
            val a = j.optString("address")
            val t = j.optString("token")
            if (a.isEmpty() || t.isEmpty()) null else ServerLink(a, t)
        } catch (e: Exception) {
            null
        }
    }

    companion object {
        const val ENTRY = "tippani.server"
        const val CHANNEL = "io.github.aaronified.tippani/tippani_server"

        @Volatile
        private var instance: TippaniServer? = null

        fun of(context: Context): TippaniServer =
            instance ?: synchronized(this) {
                instance ?: TippaniServer(
                    object : SecretSlot {
                        private val vault = AbsVault.of(context)
                        override fun get(): String? = vault.getEntry(ENTRY)
                        override fun put(value: String) = vault.putEntry(ENTRY, value)
                        override fun clear() = vault.clearEntry(ENTRY)
                    },
                ).also { instance = it }
            }

        /// The Dart half is lib/listen/player/tippani_server_channel.dart. [changed] runs after every set and
        /// clear, so what was decided about the server is forgotten.
        fun register(messenger: BinaryMessenger, context: Context, changed: () -> Unit) {
            MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
                try {
                    val server = of(context)
                    when (call.method) {
                        "setServer" -> {
                            val address = call.argument<String>("address").orEmpty().trim()
                            val token = call.argument<String>("token").orEmpty()
                            val scheme = address.substringBefore("://", "")
                            if (address.isEmpty() || token.isEmpty() || (scheme != "http" && scheme != "https")) {
                                result.error("bad_args", "address and token are required", null)
                                return@setMethodCallHandler
                            }
                            server.set(address, token)
                            changed()
                            result.success(true)
                        }
                        "clearServer" -> {
                            server.clear()
                            changed()
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    // The class only: a value must never end up in a log.
                    result.error("server_failed", e.javaClass.simpleName, null)
                }
            }
        }
    }
}
