package com.aichat.mobile.data.remote

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray

data class DevNotification(
    val id: String,
    val type: String, // "CHANGELOG" | "DEV MESSAGE" | "SECURITY"
    val title: String,
    val body: String,
    val publishedAt: String,
    val actionLabel: String? = null,
    val actionUrl: String? = null
)

class NotificationsClient(
    private val http: OkHttpClient = OkHttpClient()
) {
    suspend fun fetchNotifications(feedUrl: String): List<DevNotification> = withContext(Dispatchers.IO) {
        val remote = runCatching {
            val req = Request.Builder().url(feedUrl).build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@runCatching emptyList()
                val arr = JSONArray(resp.body?.string() ?: "[]")
                List(arr.length()) { i ->
                    val o = arr.getJSONObject(i)
                    DevNotification(
                        id = o.optString("id"),
                        type = o.optString("type", "CHANGELOG"),
                        title = o.optString("title"),
                        body = o.optString("body"),
                        publishedAt = o.optString("publishedAt", ""),
                        actionLabel = o.optString("actionLabel").takeIf { it.isNotBlank() },
                        actionUrl = o.optString("actionUrl").takeIf { it.isNotBlank() }
                    )
                }
            }
        }.getOrDefault(emptyList())

        remote.ifEmpty {
            listOf(
                DevNotification(
                    id = "v2.0.0-release",
                    type = "CHANGELOG",
                    title = "AIChat Native v2.0.0",
                    body = "Migrasi penuh ke Native Android (Kotlin + Compose) & Windows Desktop (Flutter) dengan Kaggle Recall anti-putus, Network QR Sync, dan backup .AIPack AES-256.",
                    publishedAt = "2026-11-29"
                ),
                DevNotification(
                    id = "privacy-pledge",
                    type = "DEV MESSAGE",
                    title = "Privasi 100% Lokal",
                    body = "Seluruh karakter, persona, chat, dan token Kaggle Anda hanya tersimpan di perangkat Anda. Sync antar perangkat berjalan langsung via QR & jaringan lokal.",
                    publishedAt = "2026-11-29"
                )
            )
        }
    }
}
