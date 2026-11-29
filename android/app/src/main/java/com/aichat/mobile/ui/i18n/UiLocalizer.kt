package com.aichat.mobile.ui.i18n

import android.content.Context
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.TranslatorOptions
import kotlinx.coroutines.tasks.await
import org.json.JSONObject

/**
 * Loads 12 UI language packages from assets/lang/<CODE>.json
 * and provides optional ML Kit On-Device Translation when enabled in Accessibility.
 */
class UiLocalizer(private val context: Context) {
    private var currentCode = "ID"
    private var strings: JSONObject = JSONObject()

    fun loadLanguage(code: String) {
        currentCode = code.uppercase()
        val raw = runCatching {
            context.assets.open("lang/$currentCode.json").bufferedReader(Charsets.UTF_8).use { it.readText() }
        }.getOrElse {
            runCatching {
                context.assets.open("lang/EN.json").bufferedReader(Charsets.UTF_8).use { it.readText() }
            }.getOrDefault("{}")
        }
        strings = runCatching { JSONObject(raw) }.getOrDefault(JSONObject())
    }

    fun t(dotPath: String, fallback: String): String {
        val parts = dotPath.split(".")
        var cursor: Any? = strings
        for (p in parts) {
            cursor = (cursor as? JSONObject)?.opt(p) ?: return fallback
        }
        return cursor as? String ?: fallback
    }

    suspend fun translateDynamicText(text: String, targetLangCode: String): String {
        val mlKitTarget = mapToMlKitLang(targetLangCode) ?: return text
        return runCatching {
            val options = TranslatorOptions.Builder()
                .setSourceLanguage(TranslateLanguage.ENGLISH)
                .setTargetLanguage(mlKitTarget)
                .build()
            val translator = Translation.getClient(options)
            translator.downloadModelIfNeeded().await()
            val out = translator.translate(text).await()
            translator.close()
            out
        }.getOrDefault(text)
    }

    private fun mapToMlKitLang(code: String): String? = when (code.uppercase()) {
        "AR" -> TranslateLanguage.ARABIC
        "DE" -> TranslateLanguage.GERMAN
        "EN" -> TranslateLanguage.ENGLISH
        "ES" -> TranslateLanguage.SPANISH
        "FR" -> TranslateLanguage.FRENCH
        "HI" -> TranslateLanguage.HINDI
        "ID" -> TranslateLanguage.INDONESIAN
        "JP" -> TranslateLanguage.JAPANESE
        "KO" -> TranslateLanguage.KOREAN
        "PT" -> TranslateLanguage.PORTUGUESE
        "RU" -> TranslateLanguage.RUSSIAN
        "ZH" -> TranslateLanguage.CHINESE
        else -> null
    }
}
