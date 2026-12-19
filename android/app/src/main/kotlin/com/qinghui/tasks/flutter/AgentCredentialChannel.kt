package com.qinghui.tasks.flutter

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class AgentCredentialChannel(
    context: Context,
    messenger: BinaryMessenger,
) {
    private val appContext = context.applicationContext
    private val preferences =
        appContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    private val channel = MethodChannel(messenger, CHANNEL)

    init {
        channel.setMethodCallHandler { call, result ->
            val key = call.argument<String>("key")?.trim().orEmpty()
            if (key.isEmpty() || key.length > 128) {
                result.error("bad_key", "Invalid credential key", null)
                return@setMethodCallHandler
            }
            runCatching {
                when (call.method) {
                    "read" -> read(key)
                    "write" -> {
                        val value = call.argument<String>("value") ?: ""
                        if (value.length > 16 * 1024) {
                            error("Credential is too large")
                        }
                        check(
                            preferences.edit()
                                .putString(key, encrypt(value))
                                .commit(),
                        ) { "Unable to persist credential" }
                        null
                    }
                    "delete" -> {
                        check(
                            preferences.edit().remove(key).commit(),
                        ) { "Unable to delete credential" }
                        null
                    }
                    else -> error("Unsupported credential operation")
                }
            }.onSuccess(result::success)
                .onFailure { result.error("credential_error", it.message, null) }
        }
    }

    private fun read(key: String): String? {
        val encrypted = preferences.getString(key, null) ?: return null
        return decrypt(encrypted)
    }

    private fun secretKey(): SecretKey {
        val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        val existing = store.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing
        val generator =
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val iv = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
        val body = Base64.encodeToString(encrypted, Base64.NO_WRAP)
        return "$iv:$body"
    }

    private fun decrypt(value: String): String {
        val parts = value.split(':', limit = 2)
        require(parts.size == 2) { "Stored credential is malformed" }
        val iv = Base64.decode(parts[0], Base64.NO_WRAP)
        val body = Base64.decode(parts[1], Base64.NO_WRAP)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        return cipher.doFinal(body).toString(Charsets.UTF_8)
    }

    private companion object {
        const val CHANNEL = "qinghui/agent_credentials"
        const val PREFERENCES = "qinghui_agent_credentials"
        const val KEYSTORE = "AndroidKeyStore"
        const val KEY_ALIAS = "qinghui.agent.credentials.v1"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
