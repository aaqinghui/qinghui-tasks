// Login/register/logout calls against the Qinghui server (docs/API.md). A successful auth call
// only returns the session; SyncController decides whether and when to persist it (account switch
// risk confirmation, first-login merge) and logs out the previous server session afterwards.
// Harmony counterpart: harmony/entry/src/main/ets/data/SyncEngine.ets (auth flow).
package com.qinghui.tasks.sync

import android.content.Context
import android.os.Build
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

data class HttpAuthSession(
    val token: String,
    val expiresAt: String,
    val email: String,
    val displayName: String,
    val workspaceId: String,
    val workspaceName: String,
)

class HttpAuthClient(context: Context) {
    private val appContext = context.applicationContext
    private val settings = HttpSettingsStore(appContext)

    suspend fun login(
        baseUrl: String,
        email: String,
        password: String,
    ): HttpAuthSession = withContext(Dispatchers.IO) {
        authenticate(
            path = "/v1/auth/login",
            payload = JSONObject()
                .put("email", email.trim())
                .put("password", password)
                .put("deviceName", deviceName()),
            baseUrl = baseUrl,
        )
    }

    suspend fun register(
        baseUrl: String,
        displayName: String,
        email: String,
        password: String,
    ): HttpAuthSession = withContext(Dispatchers.IO) {
        authenticate(
            path = "/v1/auth/register",
            payload = JSONObject()
                .put("displayName", displayName.trim())
                .put("email", email.trim())
                .put("password", password)
                .put("deviceName", deviceName()),
            baseUrl = baseUrl,
        )
    }

    suspend fun logout(config: HttpConnectionConfig) = withContext(Dispatchers.IO) {
        request(
            config.baseUrl,
            config,
            "POST",
            "/v1/auth/logout",
            null,
            requireSuccessBody = false,
            clearSessionOnUnauthorized = true,
        )
    }

    fun deviceName(): String {
        val model = Build.MODEL.orEmpty().trim()
        return if (model.isBlank()) "Android" else "Android · $model"
    }

    fun deviceId(): String = settings.deviceId()

    private fun authenticate(path: String, payload: JSONObject, baseUrl: String): HttpAuthSession {
        val normalized = baseUrl.trim().trimEnd('/')
        val uri = URI(normalized)
        require(uri.scheme == "https" || uri.scheme == "http") {
            "服务器地址必须以 http:// 或 https:// 开头"
        }
        require(!uri.host.isNullOrBlank() && uri.rawUserInfo == null && uri.rawQuery == null && uri.rawFragment == null) {
            "请输入有效的服务器地址"
        }
        val config = HttpConnectionConfig(normalized, "", deviceId())
        val response = request(normalized, config, "POST", path, payload, requireSuccessBody = true)
        // The server may return a partial profile; blank fields are carried through unchanged.
        val user = response.optJSONObject("user") ?: JSONObject()
        val workspace = response.optJSONObject("workspace") ?: JSONObject()
        val token = response.optString("token")
        if (token.isBlank()) throw IOException("服务器没有返回登录令牌")
        return HttpAuthSession(
            token = token,
            expiresAt = response.optString("expiresAt"),
            email = user.optString("email"),
            displayName = user.optString("displayName"),
            workspaceId = workspace.optString("id"),
            workspaceName = workspace.optString("name"),
        )
    }

    private fun request(
        baseUrl: String,
        config: HttpConnectionConfig,
        method: String,
        path: String,
        payload: JSONObject?,
        requireSuccessBody: Boolean,
        clearSessionOnUnauthorized: Boolean = false,
    ): JSONObject {
        val connection = URI(baseUrl + path).toURL().openConnection() as HttpURLConnection
        return try {
            connection.requestMethod = method
            connection.connectTimeout = 20_000
            connection.readTimeout = 30_000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("X-Device-Id", config.deviceId)
            if (config.token.isNotBlank()) {
                connection.setRequestProperty("Authorization", "Bearer ${config.token}")
            }
            if (payload != null) {
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                connection.outputStream.use { it.write(payload.toString().toByteArray(Charsets.UTF_8)) }
            }
            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (status !in 200..299) {
                if (status == 401 && clearSessionOnUnauthorized) {
                    // Only logout treats 401 as "the token is already gone"; login failures must not
                    // clear an unrelated stored session.
                    settings.clearSession()
                }
                val message = runCatching {
                    JSONObject(text).optJSONObject("error")?.optString("message")
                }.getOrNull().orEmpty()
                throw IOException(message.ifBlank { "服务器返回 HTTP $status" })
            }
            when {
                text.isBlank() && requireSuccessBody -> throw IOException("服务器返回了空登录响应")
                text.isBlank() -> JSONObject()
                else -> JSONObject(text)
            }
        } finally {
            connection.disconnect()
        }
    }
}
