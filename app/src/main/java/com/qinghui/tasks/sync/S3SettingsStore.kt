// Persisted S3 connection settings. The secret access key is encrypted with the AndroidKeyStore
// like the HTTP token, and config() stays null unless every field is present, so partial input
// never reaches the request signer.
// Harmony counterpart: harmony/entry/src/main/ets/data/S3Preferences.ets.
package com.qinghui.tasks.sync

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.net.URI
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class S3ConnectionConfig(
    val endpoint: String,
    val bucket: String,
    val objectKey: String,
    val region: String,
    val accessKeyId: String,
    val secretAccessKey: String,
)

class S3SettingsStore(context: Context) {
    private val appContext = context.applicationContext
    private val preferences = appContext.getSharedPreferences("s3_sync", Context.MODE_PRIVATE)

    fun endpoint(): String = preferences.getString("endpoint", "") ?: ""
    fun bucket(): String = preferences.getString("bucket", "") ?: ""
    fun objectKey(): String = preferences.getString("object_key", DEFAULT_OBJECT_KEY) ?: DEFAULT_OBJECT_KEY
    fun region(): String = preferences.getString("region", DEFAULT_REGION) ?: DEFAULT_REGION
    fun accessKeyId(): String = preferences.getString("access_key_id", "") ?: ""
    fun hasSecret(): Boolean = preferences.getString("secret_access_key", null).isNullOrBlank().not()
    fun isConfigured(): Boolean = config() != null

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

    fun config(): S3ConnectionConfig? {
        val secret = preferences.getString("secret_access_key", null)?.let(::decrypt).orEmpty()
        val endpointValue = endpoint().trim().trimEnd('/')
        val bucketValue = bucket().trim()
        val keyValue = objectKey().trim().trimStart('/')
        val regionValue = region().trim()
        val accessKey = accessKeyId().trim()
        if (endpointValue.isBlank() || bucketValue.isBlank() || keyValue.isBlank() || regionValue.isBlank() || accessKey.isBlank() || secret.isBlank()) return null
        // A missing or undecryptable secret (for example after a keystore reset) makes the whole
        // configuration invalid instead of silently syncing with an empty key.
        return S3ConnectionConfig(endpointValue, bucketValue, keyValue, regionValue, accessKey, secret)
    }

    fun save(
        endpoint: String,
        bucket: String,
        objectKey: String,
        region: String,
        accessKeyId: String,
        secretAccessKey: String,
    ) {
        val normalizedEndpoint = endpoint.trim().trimEnd('/')
        val uri = URI(normalizedEndpoint)
        require(uri.scheme == "https" || uri.scheme == "http") { "S3 地址必须以 http:// 或 https:// 开头" }
        require(!uri.host.isNullOrBlank() && uri.rawUserInfo == null && uri.rawQuery == null && uri.rawFragment == null) {
            "请输入有效的 S3 Endpoint"
        }
        require(bucket.trim().isNotBlank()) { "请填写 Bucket 名称" }
        require(objectKey.trim().trimStart('/').isNotBlank()) { "请填写对象路径" }
        require(region.trim().isNotBlank()) { "请填写 S3 Region" }
        require(accessKeyId.trim().isNotBlank()) { "请填写 Access Key ID" }
        val edit = preferences.edit()
            .putString("endpoint", normalizedEndpoint)
            .putString("bucket", bucket.trim())
            .putString("object_key", objectKey.trim().trimStart('/'))
            .putString("region", region.trim())
            .putString("access_key_id", accessKeyId.trim())
        if (secretAccessKey.isNotBlank()) edit.putString("secret_access_key", encrypt(secretAccessKey.trim()))
        // A blank secret keeps the previously saved one so editing endpoint/bucket does not force
        // the user to retype the credential.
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
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return generator.generateKey()
    }

    private companion object {
        const val KEY_ALIAS = "qinghui-s3-secret-v1"
        const val DEFAULT_REGION = "us-east-1"
        const val DEFAULT_OBJECT_KEY = "qinghui/tasks.json"
    }
}
