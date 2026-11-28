package io.github.aaronified.tippani.listen

import android.content.Context
import io.github.aaronified.tippani.AbsVault

/// The process-wide pieces the service and the channel share. There is one [AbsNet] so there is one refresh
/// mutex, whichever side asks first.
object ListenGraph {
    @Volatile
    private var storeInstance: ListenStore? = null
    private val nets = HashMap<String, AbsNet>()

    fun store(context: Context): ListenStore =
        storeInstance ?: synchronized(this) {
            storeInstance ?: ListenStore(PrefsKeyValue(context)).also { storeInstance = it }
        }

    /// The client for the active account (the one Dart set with `setAccount`). It reads the active account on
    /// every call, so a change of account needs no new client.
    fun net(context: Context): AbsNet = netKeyed(context, "")

    /// The client for [account]: the active one when it is the active account, so both share one mutex.
    fun netFor(context: Context, account: String): AbsNet {
        val s = store(context)
        return if (account == s.account) net(context) else netKeyed(context, account)
    }

    private fun netKeyed(context: Context, account: String): AbsNet = synchronized(this) {
        nets.getOrPut(account) {
            val app = context.applicationContext
            val s = store(app)
            AbsNet(
                object : ConnectionStore {
                    private fun name(): String? = account.ifEmpty { s.account }
                    override fun read(): String? = name()?.let { AbsVault.of(app).get(it) }
                    override fun write(json: String) {
                        name()?.let { AbsVault.of(app).put(it, json) }
                    }
                },
            )
        }
    }
}
