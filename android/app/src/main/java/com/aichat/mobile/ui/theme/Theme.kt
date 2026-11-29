package com.aichat.mobile.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

val ObsidianBg = Color(0xFF0E1013)
val ObsidianSurface = Color(0xFF171A1F)
val VerdigrisAccent = Color(0xFF5E9E8B)
val ObsidianText = Color(0xFFECEAE4)

val AlabasterBg = Color(0xFFF8F6F1)
val AlabasterSurface = Color(0xFFFFFFFF)
val DeepPineAccent = Color(0xFF2F6F5E)
val AlabasterText = Color(0xFF1D2024)

private val DarkColors = darkColorScheme(
    primary = VerdigrisAccent,
    background = ObsidianBg,
    surface = ObsidianSurface,
    onBackground = ObsidianText,
    onSurface = ObsidianText
)

private val LightColors = lightColorScheme(
    primary = DeepPineAccent,
    background = AlabasterBg,
    surface = AlabasterSurface,
    onBackground = AlabasterText,
    onSurface = AlabasterText
)

@Composable
fun AiChatTheme(
    themeMode: String = "system",
    content: @Composable () -> Unit
) {
    val darkTheme = when (themeMode) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }
    MaterialTheme(
        colorScheme = if (darkTheme) DarkColors else LightColors,
        content = content
    )
}
