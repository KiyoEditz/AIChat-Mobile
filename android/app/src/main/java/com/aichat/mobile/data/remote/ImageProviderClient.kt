package com.aichat.mobile.data.remote

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.net.URLEncoder

/**
 * Direct client-side image search supporting Pinterest (default) and Wikimedia Commons fallback
 * configurable via Settings -> Accessibility.
 */
class ImageProviderClient(
    private val http: OkHttpClient = OkHttpClient()
) {
    suspend fun searchImages(query: String, provider: String): Result<List<String>> = withContext(Dispatchers.IO) {
        runCatching {
            val encoded = URLEncoder.encode(query.trim(), "UTF-8")
            when (provider.lowercase()) {
                "wikimedia" -> searchWikimedia(encoded)
                else -> searchPinterest(encoded)
            }
        }
    }

    private fun searchPinterest(encodedQuery: String): List<String> {
        val url = "https://www.pinterest.com/resource/BaseSearchResource/get/?data=%7B%22options%22%3A%7B%22query%22%3A%22$encodedQuery%22%7D%7D"
        val req = Request.Builder()
            .url(url)
            .header("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
            .header("X-Requested-With", "XMLHttpRequest")
            .build()
        http.newCall(req).execute().use { resp ->
            val body = resp.body?.string().orEmpty()
            val regex = Regex("https://i\\.pinimg\\.com/originals/[^\"'\\\\]+\\.(?:jpg|jpeg|png|webp)")
            return regex.findAll(body).map { it.value }.distinct().take(20).toList()
        }
    }

    private fun searchWikimedia(encodedQuery: String): List<String> {
        val url = "https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=$encodedQuery&gsrnamespace=6&gsrlimit=20&prop=imageinfo&iiprop=url&format=json"
        val req = Request.Builder().url(url).build()
        http.newCall(req).execute().use { resp ->
            val json = JSONObject(resp.body?.string() ?: "{}")
            val pages = json.optJSONObject("query")?.optJSONObject("pages") ?: return emptyList()
            val results = mutableListOf<String>()
            val keys = pages.keys()
            while (keys.hasNext()) {
                val page = pages.optJSONObject(keys.next()) ?: continue
                val info = page.optJSONArray("imageinfo") ?: continue
                if (info.length() > 0) {
                    val imgUrl = info.getJSONObject(0).optString("url")
                    if (imgUrl.isNotEmpty()) results.add(imgUrl)
                }
            }
            return results
        }
    }
}
