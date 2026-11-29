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

    var kaggleUsername: String
        get() = prefs.getString("kaggle_username", "") ?: ""
        set(value) = prefs.edit().putString("kaggle_username", value.trim()).apply()

    var kaggleKey: String
        get() = prefs.getString("kaggle_key", "") ?: ""
        set(value) = prefs.edit().putString("kaggle_key", value.trim()).apply()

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

    var chatFontSizeSp: Int
        get() = prefs.getInt("chat_font_size_sp", 16)
        set(value) = prefs.edit().putInt("chat_font_size_sp", value).apply()
}
