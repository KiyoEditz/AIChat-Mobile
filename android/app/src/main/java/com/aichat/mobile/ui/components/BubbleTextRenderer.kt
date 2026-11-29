package com.aichat.mobile.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/**
 * Renders chat bubbles matching public/styles.css:
 * - Assistant: Editorial Serif, 16sp, lineHeight ~1.62, 2dp left accent bar, muted italic *action*
 * - User: Sans-Serif, 16sp, lineHeight ~1.58, calm tinted surface
 */
@Composable
fun ChatBubble(
    text: String,
    isUser: Boolean,
    status: String = "DONE",
    fontSizeSp: Int = 16,
    speakerName: String? = null,
    onRecallClick: (() -> Unit)? = null
) {
    val accent = MaterialTheme.colorScheme.primary
    val textPrimary = MaterialTheme.colorScheme.onSurface
    val surfaceColor = if (isUser) {
        accent.copy(alpha = 0.16f)
    } else {
        MaterialTheme.colorScheme.surface
    }
    val borderColor = if (isUser) {
        accent.copy(alpha = 0.35f)
    } else {
        textPrimary.copy(alpha = 0.08f)
    }

    val bubbleShape = if (isUser) {
        RoundedCornerShape(topStart = 12.dp, topEnd = 12.dp, bottomStart = 12.dp, bottomEnd = 4.dp)
    } else {
        RoundedCornerShape(topStart = 3.dp, topEnd = 12.dp, bottomStart = 3.dp, bottomEnd = 12.dp)
    }

    val styledText = remember(text, textPrimary) {
        parseEditorialRoleplayText(text, textPrimary)
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 4.dp),
        horizontalArrangement = if (isUser) Arrangement.End else Arrangement.Start
    ) {
        Column(
            modifier = Modifier.widthIn(max = 340.dp),
            horizontalAlignment = if (isUser) Alignment.End else Alignment.Start
        ) {
            if (!speakerName.isNullOrBlank()) {
                Text(
                    text = speakerName,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = accent,
                    modifier = Modifier.padding(bottom = 3.dp, start = 2.dp)
                )
            }

            Box(
                modifier = Modifier
                    .background(surfaceColor, bubbleShape)
                    .border(1.dp, borderColor, bubbleShape)
                    .then(
                        if (!isUser) {
                            Modifier.drawBehind {
                                drawLine(
                                    color = accent,
                                    start = Offset(1.dp.toPx(), 4.dp.toPx()),
                                    end = Offset(1.dp.toPx(), size.height - 4.dp.toPx()),
                                    strokeWidth = 2.dp.toPx()
                                )
                            }
                        } else Modifier
                    )
                    .padding(horizontal = 16.dp, vertical = 12.dp)
            ) {
                Text(
                    text = styledText,
                    fontFamily = if (isUser) FontFamily.SansSerif else FontFamily.Serif,
                    fontSize = fontSizeSp.sp,
                    lineHeight = (fontSizeSp * if (isUser) 1.58f else 1.62f).sp,
                    letterSpacing = if (isUser) 0.sp else 0.003.em,
                    color = textPrimary
                )
            }

            if (status == "INTERRUPTED") {
                Spacer(modifier = Modifier.height(2.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "Koneksi terputus • ",
                        fontSize = 11.sp,
                        color = Color(0xFFC88A4B)
                    )
                    if (onRecallClick != null) {
                        TextButton(onClick = onRecallClick) {
                            Text("Recall dari Kaggle", fontSize = 11.sp)
                        }
                    }
                }
            }
        }
    }
}

private fun parseEditorialRoleplayText(input: String, textPrimary: Color): AnnotatedString {
    return buildAnnotatedString {
        val tokenRegex = Regex("(`[^`]+`|\\*\\*[^*]+\\*\\*|\\*[^*]+\\*)")
        var lastIndex = 0
        for (match in tokenRegex.findAll(input)) {
            if (match.range.first > lastIndex) {
                append(input.substring(lastIndex, match.range.first))
            }
            val token = match.value
            when {
                token.startsWith("`") && token.endsWith("`") -> {
                    pushStyle(
                        SpanStyle(
                            fontFamily = FontFamily.Monospace,
                            background = textPrimary.copy(alpha = 0.08f)
                        )
                    )
                    append(token.removeSurrounding("`"))
                    pop()
                }
                token.startsWith("**") && token.endsWith("**") -> {
                    pushStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = textPrimary))
                    append(token.removeSurrounding("**"))
                    pop()
                }
                token.startsWith("*") && token.endsWith("*") -> {
                    pushStyle(
                        SpanStyle(
                            fontStyle = FontStyle.Italic,
                            color = textPrimary.copy(alpha = 0.58f)
                        )
                    )
                    append(token.removeSurrounding("*"))
                    pop()
                }
                else -> append(token)
            }
            lastIndex = match.range.last + 1
        }
        if (lastIndex < input.length) {
            append(input.substring(lastIndex))
        }
    }
}
