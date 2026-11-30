package com.aichat.mobile.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import kotlin.math.pow

data class CuratedPalette(
    val name: String,
    val accentHex: String,
    val bgHex: String,
    val isLight: Boolean
)

/**
 * Exact port of AI Chat/public/theme.js & styles.css color-mix design tokens.
 */
class AiThemeTokens(
    val bgBase: Color,
    val accentBase: Color
) {
    val isLight: Boolean = relativeLuminance(bgBase) > 0.45
    val mixTarget: Color = if (isLight) Color.Black else Color.White

    val bgPrimary: Color = bgBase
    val bgSecondary: Color = lerp(bgBase, mixTarget, 0.05f)
    val bgTertiary: Color = lerp(bgBase, mixTarget, 0.10f)
    val bgElevated: Color = lerp(bgBase, mixTarget, 0.14f)
    val bgHover: Color = lerp(bgBase, mixTarget, 0.18f)

    val accentPrimary: Color = accentBase
    val accentGlow: Color = accentBase.copy(alpha = 0.15f)

    val textPrimary: Color = if (isLight) Color(0xFF24272B) else Color(0xFFDEDAD2)
    val textSecondary: Color = lerp(textPrimary, bgBase, 0.32f)
    val textMuted: Color = lerp(textPrimary, bgBase, 0.50f)
    val textOnAccent: Color = if (relativeLuminance(accentBase) > 0.42) Color(0xFF111418) else Color.White

    val borderSubtle: Color = lerp(bgBase, mixTarget, 0.10f)
    val borderColor: Color = lerp(bgBase, mixTarget, 0.16f)
    val borderHover: Color = lerp(bgBase, mixTarget, 0.26f)
    val borderAccent: Color = accentBase.copy(alpha = 0.42f)

    val bubbleAssistant: Color = lerp(bgBase, mixTarget, 0.04f)
    val bubbleUser: Color = lerp(bgTertiary, accentBase, 0.20f)
    val bubbleUserBorder: Color = lerp(borderColor, accentBase, 0.38f)

    val actionAssistant: Color = lerp(textPrimary, bgBase, 0.42f)
    val actionUser: Color = lerp(textPrimary, bgBase, 0.38f)

    val success: Color = if (isLight) Color(0xFF2E7D5B) else Color(0xFF4E9F76)
    val warning: Color = if (isLight) Color(0xFFB7791F) else Color(0xFFD4943A)
    val danger: Color = if (isLight) Color(0xFFB83B3B) else Color(0xFFC95B5B)

    companion object {
        const val DARK_BG_HEX = "#0E1013"
        const val DARK_ACCENT_HEX = "#5E9E8B"
        const val LIGHT_BG_HEX = "#F6F7F8"
        const val LIGHT_ACCENT_HEX = "#2F6F5E"

        val CURATED_PALETTES = listOf(
            CuratedPalette("Obsidian & Verdigris", "#5E9E8B", "#0E1013", false),
            CuratedPalette("Slate & Nord Blue", "#6488A8", "#0F1318", false),
            CuratedPalette("Warm Peat & Amber", "#C88A4B", "#141210", false),
            CuratedPalette("Deep Forest & Moss", "#689D6A", "#101412", false),
            CuratedPalette("Crimson Ink & Rose", "#B86B77", "#141012", false),
            CuratedPalette("Alabaster & Deep Pine", "#2F6F5E", "#F6F7F8", true)
        )

        fun parseHex(hex: String, fallback: Color): Color {
            val clean = hex.trim().removePrefix("#")
            if (clean.length != 6) return fallback
            return runCatching { Color(("FF$clean").toLong(16)) }.getOrDefault(fallback)
        }

        private fun relativeLuminance(c: Color): Double {
            fun ch(v: Float): Double {
                val d = v.toDouble()
                return if (d <= 0.03928) d / 12.92 else ((d + 0.055) / 1.055).pow(2.4)
            }
            return 0.2126 * ch(c.red) + 0.7152 * ch(c.green) + 0.0722 * ch(c.blue)
        }
    }
}

val LocalAiTokens = staticCompositionLocalOf {
    AiThemeTokens(Color(0xFF0E1013), Color(0xFF5E9E8B))
}

@Composable
fun AiChatTheme(
    themeMode: String = "system",
    accentHex: String = AiThemeTokens.DARK_ACCENT_HEX,
    bgHex: String = AiThemeTokens.DARK_BG_HEX,
    content: @Composable () -> Unit
) {
    val systemDark = isSystemInDarkTheme()
    val effectiveBg: Color
    val effectiveAccent: Color
    when (themeMode) {
        "system" -> {
            effectiveBg = if (systemDark) Color(0xFF0E1013) else Color(0xFFF6F7F8)
            effectiveAccent = if (systemDark) Color(0xFF5E9E8B) else Color(0xFF2F6F5E)
        }
        "light" -> {
            effectiveBg = AiThemeTokens.parseHex(bgHex, Color(0xFFF6F7F8))
            effectiveAccent = AiThemeTokens.parseHex(accentHex, Color(0xFF2F6F5E))
        }
        else -> {
            effectiveBg = AiThemeTokens.parseHex(bgHex, Color(0xFF0E1013))
            effectiveAccent = AiThemeTokens.parseHex(accentHex, Color(0xFF5E9E8B))
        }
    }

    val tokens = AiThemeTokens(effectiveBg, effectiveAccent)
    val scheme = if (tokens.isLight) {
        lightColorScheme(
            primary = tokens.accentPrimary,
            onPrimary = tokens.textOnAccent,
            background = tokens.bgPrimary,
            surface = tokens.bgSecondary,
            onBackground = tokens.textPrimary,
            onSurface = tokens.textPrimary,
            error = tokens.danger
        )
    } else {
        darkColorScheme(
            primary = tokens.accentPrimary,
            onPrimary = tokens.textOnAccent,
            background = tokens.bgPrimary,
            surface = tokens.bgSecondary,
            onBackground = tokens.textPrimary,
            onSurface = tokens.textPrimary,
            error = tokens.danger
        )
    }

    CompositionLocalProvider(LocalAiTokens provides tokens) {
        MaterialTheme(
            colorScheme = scheme,
            content = content
        )
    }
}
