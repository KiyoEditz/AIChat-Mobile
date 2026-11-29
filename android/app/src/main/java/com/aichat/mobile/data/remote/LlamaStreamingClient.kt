package com.aichat.mobile.data.remote

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.sse.EventSource
import okhttp3.sse.EventSourceListener
import okhttp3.sse.EventSources
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.TimeUnit

sealed class StreamEvent {
    data class Token(val text: String) : StreamEvent()
    data class Done(val finishReason: String?) : StreamEvent()
    data class Interrupted(val requestId: String, val reason: String) : StreamEvent()
}

data class RecallResult(
    val requestId: String,
    val done: Boolean,
    val content: String,
    val finishReason: String?
)

data class SamplerConfig(
    val temperature: Double = 0.8,
    val topP: Double = 0.95,
    val minP: Double = 0.05,
    val repeatPenalty: Double = 1.1,
    val dryMultiplier: Double = 0.8,
    val dryBase: Double = 1.75,
    val dryAllowedLength: Int = 2,
    val maxTokens: Int = 1024
)

class LlamaStreamingClient(
    private val http: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS) // Unlimited for SSE
        .build()
) {
    /** Case-insensitive {{user}} macro replacement matching desktop server.js */
    fun applyUserMacro(text: String, userName: String): String {
        return text.replace(Regex("\\{\\{user\\}\\}", RegexOption.IGNORE_CASE), userName)
    }

    fun streamChatCompletion(
        baseUrl: String,
        apiKey: String,
        model: String,
        messages: List<Pair<String, String>>,
        sampler: SamplerConfig = SamplerConfig(),
        requestId: String = UUID.randomUUID().toString()
    ): Flow<StreamEvent> = callbackFlow {
        val msgArray = JSONArray().apply {
            messages.forEach { (role, content) ->
                put(JSONObject().put("role", role).put("content", content))
            }
        }
        val bodyJson = JSONObject().apply {
            put("model", model)
            put("messages", msgArray)
            put("stream", true)
            put("temperature", sampler.temperature)
            put("top_p", sampler.topP)
            put("min_p", sampler.minP)
            put("repeat_penalty", sampler.repeatPenalty)
            put("dry_multiplier", sampler.dryMultiplier)
            put("dry_base", sampler.dryBase)
            put("dry_allowed_length", sampler.dryAllowedLength)
            put("max_tokens", sampler.maxTokens)
        }

        val request = Request.Builder()
            .url("${baseUrl.trimEnd('/')}/v1/chat/completions")
            .header("Authorization", "Bearer $apiKey")
            .header("Content-Type", "application/json")
            .header("x-request-id", requestId)
            .post(bodyJson.toString().toRequestBody("application/json".toMediaType()))
            .build()

        var finished = false
        val listener = object : EventSourceListener() {
            override fun onEvent(eventSource: EventSource, id: String?, type: String?, data: String) {
                if (data == "[DONE]") {
                    finished = true
                    trySend(StreamEvent.Done(null))
                    close()
                    return
                }
                runCatching {
                    val json = JSONObject(data)
                    val choices = json.optJSONArray("choices") ?: return@runCatching
                    if (choices.length() > 0) {
                        val choice = choices.getJSONObject(0)
                        val delta = choice.optJSONObject("delta")
                        val token = delta?.optString("content", "") ?: ""
                        if (token.isNotEmpty()) {
                            trySend(StreamEvent.Token(token))
                        }
                        val reason = choice.optString("finish_reason", "")
                        if (reason.isNotEmpty() && reason != "null") {
                            finished = true
                            trySend(StreamEvent.Done(reason))
                            close()
                        }
                    }
                }
            }

            override fun onFailure(eventSource: EventSource, t: Throwable?, response: Response?) {
                if (!finished) {
                    trySend(StreamEvent.Interrupted(requestId, t?.message ?: "Connection lost"))
                }
                close()
            }

            override fun onClosed(eventSource: EventSource) {
                if (!finished) {
                    trySend(StreamEvent.Interrupted(requestId, "Stream closed unexpectedly"))
                }
                close()
            }
        }

        val eventSource = EventSources.createFactory(http).newEventSource(request, listener)
        awaitClose { eventSource.cancel() }
    }

    /**
     * Recall completed or in-progress generation from Kaggle Gateway when mobile connection dropped.
     */
    suspend fun recallGeneration(
        baseUrl: String,
        apiKey: String,
        requestId: String
    ): Result<RecallResult> = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder()
                .url("${baseUrl.trimEnd('/')}/__aichat_admin/generation/$requestId")
                .header("Authorization", "Bearer $apiKey")
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) error("Recall HTTP ${resp.code}")
                val json = JSONObject(resp.body?.string() ?: "{}")
                RecallResult(
                    requestId = json.optString("request_id", requestId),
                    done = json.optBoolean("done", false),
                    content = json.optString("content", ""),
                    finishReason = json.optString("finish_reason").takeIf { it.isNotEmpty() && it != "null" }
                )
            }
        }
    }
}
