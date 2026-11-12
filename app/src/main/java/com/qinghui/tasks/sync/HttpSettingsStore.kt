package com.qinghui.tasks.sync

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.net.URI
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class HttpConnectionConfig(
    val baseUrl: String,
    val token: String,
    val deviceId: String,
)

class HttpSettingsStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("http_sync", Context.MODE_PRIVATE)

    fun baseUrl(): String = preferences.getString("base_url", "") ?: ""

    fun token(): String = preferences.getString("token", null)?.let(::decrypt).orEmpty()

    fun autoSyncEnabled(): Boolean = preferences.getBoolean("auto_sync", true)

    fun setAutoSyncEnabled(enabled: Boolean) {
        preferences.edit().putBoolean("auto_sync", enabled).apply()
    }

    fun lastRevision(): Long = preferences.getLong("last_revision", 0L)

    fun recordRevision(revision: Long) {
        preferences.edit().putLong("last_revision", revision.coerceAtLeast(0L)).apply()
    }

    fun lastSyncAt(): Long = preferences.getLong("last_sync_at", 0L)

    fun lastSyncStatus(): String = preferences.getString("last_sync_status", "") ?: ""

    fun recordSyncStatus(status: String, at: Long = System.currentTimeMillis()) {
        preferences.edit()
            .putString("last_sync_status", status)
            .putLong("last_sync_at", at)
            .apply()
    }

    fun deviceId(): String {
        preferences.getString("device_id", null)?.takeIf { it.isNotBlank() }?.let { return it }
        val generated = "android_${UUID.randomUUID().toString().replace("-", "").take(24)}"
        preferences.edit().putString("device_id", generated).apply()
        return generated
    }

    fun config(): HttpConnectionConfig? {
        val normalizedUrl = baseUrl().trim().trimEnd('/')
        val savedToken = token()
        if (normalizedUrl.isBlank() || savedToken.isBlank()) return null
        return HttpConnectionConfig(normalizedUrl, savedToken, deviceId())
    }

    fun isConfigured(): Boolean = config() != null

    fun save(baseUrl: String, token: String) {
        val normalized = baseUrl.trim().trimEnd('/')
        val uri = URI(normalized)
        require(uri.scheme == "https" || uri.scheme == "http") {
            "服务器地址必须以 http:// 或 https:// 开头"
        }
        require(!uri.host.isNullOrBlank() && uri.rawUserInfo == null && uri.rawQuery == null && uri.rawFragment == null) {
            "请输入有效的服务器地址"
        }
        val edit = preferences.edit()
            .putString("base_url", normalized)
            .putString("device_id", deviceId())
        if (token.isNotBlank()) edit.putString("token", encrypt(token.trim()))
        edit.apply()
    }

    fun clear() {
        preferences.edit().clear().apply()
    }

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
        const val KEY_ALIAS = "qinghui-http-token-v1"
    }
}
