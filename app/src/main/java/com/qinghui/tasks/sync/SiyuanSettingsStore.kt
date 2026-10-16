package com.qinghui.tasks.sync

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class SiyuanSettingsStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("siyuan_sync", Context.MODE_PRIVATE)

    fun baseUrl(): String = preferences.getString("base_url", "") ?: ""

    fun autoSyncEnabled(): Boolean = preferences.getBoolean("auto_sync", true)

    fun setAutoSyncEnabled(enabled: Boolean) {
        preferences.edit().putBoolean("auto_sync", enabled).apply()
    }

    fun lastSyncAt(): Long = preferences.getLong("last_sync_at", 0L)

    fun lastSyncStatus(): String = preferences.getString("last_sync_status", "") ?: ""

    fun recordSyncCompleted(at: Long) {
        preferences.edit().putLong("last_sync_at", at).apply()
    }

    fun recordSyncStatus(status: String) {
        preferences.edit().putString("last_sync_status", status).apply()
    }

    fun save(baseUrl: String, token: String) {
        preferences.edit().putString("base_url", baseUrl.trim().trimEnd('/')).apply()
        if (token.isNotBlank()) preferences.edit().putString("token", encrypt(token.trim())).apply()
    }

    fun token(): String = preferences.getString("token", null)?.let(::decrypt).orEmpty()

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv + encrypted, Base64.NO_WRAP)
    }

    private fun decrypt(value: String): String = runCatching {
        val packed = Base64.decode(value, Base64.NO_WRAP)
        val iv = packed.copyOfRange(0, 12)
        val encrypted = packed.copyOfRange(12, packed.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        String(cipher.doFinal(encrypted), Charsets.UTF_8)
    }.getOrDefault("")

    private fun secretKey(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return generator.generateKey()
    }

    private companion object {
        const val KEY_ALIAS = "qinghui-siyuan-token-v1"
    }
}
