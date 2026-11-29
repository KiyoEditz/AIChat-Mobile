package com.aichat.mobile.data.remote

import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class TunnelState(
    val runId: String,
    val tunnelUrl: String,
    val apiKey: String,
    val modelRepo: String
)

/**
 * Pure Kotlin Kaggle REST API v1 client (no Python `kaggle` package required).
 */
class KaggleApiClient(
    private val http: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()
) {
    private fun authHeader(username: String, key: String): String {
        val raw = "$username:$key".toByteArray(Charsets.UTF_8)
        return "Basic " + Base64.encodeToString(raw, Base64.NO_WRAP)
    }

    fun parseKaggleJson(rawJson: String): Pair<String, String>? = runCatching {
        val json = JSONObject(rawJson)
        val u = json.getString("username").trim()
        val k = json.getString("key").trim()
        if (u.isNotEmpty() && k.isNotEmpty()) u to k else null
    }.getOrNull()

    suspend fun pushAndStartKernel(
        username: String,
        key: String,
        kernelScript: String,
        kernelSlug: String = "aichat-kaggle-server"
    ): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val payload = JSONObject().apply {
                put("slug", "$username/$kernelSlug")
                put("newTitle", "aichat kaggle server")
                put("text", kernelScript)
                put("language", "python")
                put("kernelType", "script")
                put("isPrivate", true)
                put("enableGpu", true)
                put("enableInternet", true)
            }
            val req = Request.Builder()
                .url("https://www.kaggle.com/api/v1/kernels/push")
                .header("Authorization", authHeader(username, key))
                .header("Content-Type", "application/json")
                .post(payload.toString().toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) error("Kaggle push HTTP ${resp.code}: ${resp.body?.string()}")
                "Kernel push submitted"
            }
        }
    }

    suspend fun getKernelStatus(
        username: String,
        key: String,
        kernelSlug: String = "aichat-kaggle-server"
    ): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val url = "https://www.kaggle.com/api/v1/kernels/status?userName=$username&kernelSlug=$kernelSlug"
            val req = Request.Builder()
                .url(url)
                .header("Authorization", authHeader(username, key))
                .header("Accept", "application/json")
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) error("Kaggle status HTTP ${resp.code}")
                val json = JSONObject(resp.body?.string() ?: "{}")
                json.optString("status", "unknown")
            }
        }
    }

    suspend fun fetchTunnelState(
        username: String,
        key: String,
        datasetSlug: String = "aichat-kaggle-tunnel"
    ): Result<TunnelState> = withContext(Dispatchers.IO) {
        runCatching {
            val url = "https://www.kaggle.com/api/v1/datasets/download/$username/$datasetSlug/tunnel_state.json"
            val req = Request.Builder()
                .url(url)
                .header("Authorization", authHeader(username, key))
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) error("Tunnel download HTTP ${resp.code}")
                val json = JSONObject(resp.body?.string() ?: "{}")
                TunnelState(
                    runId = json.optString("run_id"),
                    tunnelUrl = json.optString("tunnel_url").trimEnd('/'),
                    apiKey = json.optString("api_key", "sk-kaggle-local"),
                    modelRepo = json.optString("model_repo")
                )
            }
        }
    }

    suspend fun sendHeartbeat(baseUrl: String, apiKey: String): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder()
                .url("$baseUrl/__aichat_admin/heartbeat")
                .header("Authorization", "Bearer $apiKey")
                .build()
            http.newCall(req).execute().use { it.isSuccessful }
        }.getOrDefault(false)
    }

    suspend fun sendShutdown(baseUrl: String, apiKey: String): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder()
                .url("$baseUrl/__aichat_admin/shutdown")
                .header("Authorization", "Bearer $apiKey")
                .post("{}".toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(req).execute().use { it.isSuccessful }
        }.getOrDefault(false)
    }
}
