package io.github.aaronified.tippani

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/// The Keystore-backed store for the Tippani server's address and device token ([TippaniServer]).
///
/// The key lives in the Android Keystore and never leaves it; only the encrypted text is stored. It is native on
/// purpose: the player service reads the server's address and token with the app closed and no Dart engine running
/// (Android Auto). Until ADR-0059 it also held one Audiobookshelf sign-in per account; those entries are removed
/// by [forgetAudiobookshelfSignIns] and nothing writes one any more.
///
/// Nothing here logs a value.
class AbsVault private constructor(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /// Deletes every Audiobookshelf sign-in an earlier version of the app kept here (entries named `abs.<account>`),
    /// so a token the phone no longer uses does not stay on it.
    @Synchronized
    fun forgetAudiobookshelfSignIns() {
        val old = prefs.all.keys.filter { it.startsWith("abs.") }
        if (old.isEmpty()) return
        // commit, not apply: a credential being removed must be gone from disk before the call returns
        prefs.edit().apply { old.forEach { remove(it) } }.commit()
    }

    @Synchronized
    fun getEntry(entry: String): String? {
        val stored = prefs.getString(entry, null) ?: return null
        return try {
            val raw = Base64.decode(stored, Base64.NO_WRAP)
            val iv = raw.copyOfRange(0, IV_BYTES)
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(TAG_BITS, iv))
            String(cipher.doFinal(raw, IV_BYTES, raw.size - IV_BYTES), Charsets.UTF_8)
        } catch (e: Exception) {
            // The key was lost (a restore onto another phone, a cleared lock screen): the entry is
            // unreadable, so forget it and let the person sign in again.
            prefs.edit().remove(entry).apply()
            null
        }
    }

    @Synchronized
    fun putEntry(entry: String, value: String) {
        val cipher = Cipher.getInstance(TRANSFORM)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        prefs.edit().putString(entry, Base64.encodeToString(sealed, Base64.NO_WRAP)).apply()
    }

    @Synchronized
    fun clearEntry(entry: String) {
        // commit, not apply: a cleared credential must be on disk before the call returns
        prefs.edit().remove(entry).commit()
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(
                ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }

    companion object {
        private const val FILE = "abs_vault"
        private const val ALIAS = "tippani_abs_vault"
        private const val TRANSFORM = "AES/GCM/NoPadding"
        private const val IV_BYTES = 12
        private const val TAG_BITS = 128

        @Volatile
        private var instance: AbsVault? = null

        fun of(context: Context): AbsVault =
            instance ?: synchronized(this) {
                instance ?: AbsVault(context.applicationContext).also { instance = it }
            }
    }
}
