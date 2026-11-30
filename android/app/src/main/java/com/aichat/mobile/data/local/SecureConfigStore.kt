package com.aichat.mobile.data.local

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * Stores sensitive credentials (API_KEY, Kaggle Username & Key) in Android Keystore
 * and Accessibility / Appearance preferences locally.
 */
class SecureConfigStore(context: Context) {
    private val masterKey = MasterKey.Builder(context)
        .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
        .build()

    private val prefs = EncryptedSharedPreferences.create(
        context,
        "aichat_secure_prefs",
        masterKey,
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )

    var baseUrl: String
        get() = prefs.getString("base_url", "") ?: ""
        set(value) = prefs.edit().putString("base_url", value.trim().trimEnd('/')).apply()

    var apiKey: String
        get() = prefs.getString("api_key", "sk-kaggle-local") ?: "sk-kaggle-local"
        set(value) = prefs.edit().putString("api_key", value.trim()).apply()

    var modelAlias: String
        get() = prefs.getString("model_alias", "character1") ?: "character1"
        set(value) = prefs.edit().putString("model_alias", value.trim()).apply()

    var kaggleUsername: String
        get() = prefs.getString("kaggle_username", "") ?: ""
        set(value) = prefs.edit().putString("kaggle_username", value.trim()).apply()

    var kaggleKey: String
        get() = prefs.getString("kaggle_key", "") ?: ""
        set(value) = prefs.edit().putString("kaggle_key", value.trim()).apply()

    var kaggleKernelSlug: String
        get() = prefs.getString("kaggle_kernel_slug", "aichat-kaggle-server") ?: "aichat-kaggle-server"
        set(value) = prefs.edit().putString("kaggle_kernel_slug", value.trim()).apply()

    var kaggleDatasetSlug: String
        get() = prefs.getString("kaggle_dataset_slug", "aichat-kaggle-tunnel") ?: "aichat-kaggle-tunnel"
        set(value) = prefs.edit().putString("kaggle_dataset_slug", value.trim()).apply()

    var uiLanguageCode: String
        get() = prefs.getString("ui_lang", "ID") ?: "ID"
        set(value) = prefs.edit().putString("ui_lang", value).apply()

    var autoTranslateUiEnabled: Boolean
        get() = prefs.getBoolean("a11y_auto_translate_ui", false)
        set(value) = prefs.edit().putBoolean("a11y_auto_translate_ui", value).apply()

    var imageProvider: String
        get() = prefs.getString("a11y_image_provider", "pinterest") ?: "pinterest"
        set(value) = prefs.edit().putString("a11y_image_provider", value).apply()

    var themeMode: String
        get() = prefs.getString("theme_mode", "system") ?: "system"
        set(value) = prefs.edit().putString("theme_mode", value).apply()

    var accentHex: String
        get() = prefs.getString("accent_hex", "#5E9E8B") ?: "#5E9E8B"
        set(value) = prefs.edit().putString("accent_hex", value).apply()

    var bgHex: String
        get() = prefs.getString("bg_hex", "#0E1013") ?: "#0E1013"
        set(value) = prefs.edit().putString("bg_hex", value).apply()

    var fontSizePreset: String
        get() = prefs.getString("font_size_preset", "medium") ?: "medium"
        set(value) = prefs.edit().putString("font_size_preset", value).apply()

    val chatFontSizeSp: Int
        get() = when (fontSizePreset) {
            "small" -> 14
            "large" -> 18
            else -> 16
        }
}
