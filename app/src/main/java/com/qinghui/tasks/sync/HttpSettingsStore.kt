// Persisted HTTP account settings. The session token is encrypted with an AndroidKeyStore
// AES-GCM key; workspace id/email identify the account, and last_revision is the resumable pull
// cursor. clearSession() keeps the account binding so the UI can ask for re-login, while
// unbindAccount() removes the identity entirely on logout.
// Harmony counterparts: data/SecureSessionStore.ets and data/HttpSettingsStore.ets.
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

    // An undecryptable token decrypts to ""; config() then reports unconfigured and the UI asks
    // for a fresh login.
    fun token(): String = preferences.getString("token", null)?.let(::decrypt).orEmpty()

    fun accountEmail(): String = preferences.getString("account_email", "") ?: ""

    fun accountDisplayName(): String = preferences.getString("account_display_name", "") ?: ""

    fun workspaceName(): String = preferences.getString("workspace_name", "") ?: ""

    fun workspaceId(): String = preferences.getString("workspace_id", "") ?: ""

    fun hasBoundAccount(): Boolean = workspaceId().isNotBlank()

    fun hasServerUrl(): Boolean = baseUrl().isNotBlank()

    fun sessionExpiresAt(): String = preferences.getString("session_expires_at", "") ?: ""

    fun autoSyncEnabled(): Boolean = preferences.getBoolean("auto_sync", true)

    fun setAutoSyncEnabled(enabled: Boolean) {
        preferences.edit().putBoolean("auto_sync", enabled).apply()
    }

    fun lastRevision(): Long = preferences.getLong("last_revision", 0L)

    fun recordRevision(revision: Long) {
        // Revisions are non-negative server watermarks; clamp defensively so a malformed response
        // cannot persist a negative cursor.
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

    fun saveSession(
        baseUrl: String,
        token: String,
        email: String,
        displayName: String,
        workspaceId: String,
        workspaceName: String,
        expiresAt: String,
    ) {
        val normalized = baseUrl.trim().trimEnd('/')
        val uri = URI(normalized)
        require(uri.scheme == "https" || uri.scheme == "http") {
            "服务器地址必须以 http:// 或 https:// 开头"
        }
        require(!uri.host.isNullOrBlank() && uri.rawUserInfo == null && uri.rawQuery == null && uri.rawFragment == null) {
            "请输入有效的服务器地址"
        }
        require(token.isNotBlank()) { "登录令牌为空" }
        // Keep the pull cursor only for the same workspace on the same server; otherwise start from
        // revision 0 so the new account's full history is fetched.
        val previousRevision = if (this.workspaceId() == workspaceId.trim() && baseUrl() == normalized &&
            accountEmail().equals(email.trim(), ignoreCase = true)
        ) lastRevision() else 0L
        preferences.edit()
            .putString("base_url", normalized)
            .putString("device_id", deviceId())
            .putString("token", encrypt(token.trim()))
            .putString("account_email", email.trim())
            .putString("account_display_name", displayName.trim())
            .putString("workspace_id", workspaceId.trim())
            .putString("workspace_name", workspaceName.trim())
            .putString("session_expires_at", expiresAt.trim())
            .remove("session_invalidated")
            .putLong("last_revision", previousRevision)
            .putLong("last_sync_at", 0L)
            .putString("last_sync_status", "")
            .apply()
    }

    fun clearSession() {
        // Keep the account identity but mark the token invalid; SyncController consumes the flag
        // to refresh the UI exactly once instead of showing a permanent error.
        preferences.edit()
            .putBoolean("session_invalidated", true)
            .remove("token")
            .remove("session_expires_at")
            .apply()
    }

    fun unbindAccount() {
        preferences.edit().remove("token").remove("account_email").remove("account_display_name")
            .remove("workspace_id").remove("workspace_name").remove("session_expires_at")
            .remove("last_revision").remove("last_sync_at").remove("last_sync_status")
            .remove("session_invalidated").commit()
    }

    fun consumeSessionInvalidation(): Boolean {
        // One-shot: the first reader clears the flag so a later screen does not repeat the prompt.
        if (!preferences.getBoolean("session_invalidated", false)) return false
        preferences.edit().remove("session_invalidated").commit()
        return true
    }

    fun clear() {
        preferences.edit().clear().apply()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        // Store the 12-byte IV in front of the ciphertext; GCM requires it for decryption and it is
        // not secret.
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
