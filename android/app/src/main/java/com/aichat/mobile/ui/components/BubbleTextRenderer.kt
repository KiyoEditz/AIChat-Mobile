package com.aichat.mobile.ui.components

import android.graphics.BitmapFactory
import android.util.Base64
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.aichat.mobile.ui.theme.AiThemeTokens
import com.aichat.mobile.ui.theme.LocalAiTokens
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun RoundedSquareAvatar(
    avatarPath: String?,
    fallbackLabel: String,
    size: Dp = 34.dp,
    radius: Dp = 6.dp,
    active: Boolean = false
) {
    val t = LocalAiTokens.current
    val bmp = remember(avatarPath) {
        if (avatarPath != null && avatarPath.startsWith("data:image")) {
            runCatching {
                val b64 = avatarPath.substringAfter("base64,")
                val bytes = Base64.decode(b64, Base64.DEFAULT)
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
            }.getOrNull()
        } else null
    }
    val shape = RoundedCornerShape(radius)
    Box(
        modifier = Modifier
            .size(size)
            .clip(shape)
            .background(t.bgElevated)
            .border(1.dp, if (active) t.borderAccent else t.borderColor, shape),
        contentAlignment = Alignment.Center
    ) {
        if (bmp != null) {
            Image(
                bitmap = bmp,
                contentDescription = fallbackLabel,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Text(
                text = fallbackLabel.take(1).uppercase().ifEmpty { "?" },
                fontSize = (size.value * 0.42f).sp,
                fontWeight = FontWeight.SemiBold,
                color = if (active) t.accentPrimary else t.textSecondary
            )
        }
    }
}

/**
 * Exact port of .message, .message-bubble, .alternate-nav, .message-meta & inline edit from styles.css.
 */
@Composable
fun ChatBubble(
    text: String,
    isUser: Boolean,
    status: String = "DONE",
    fontSizeSp: Int = 16,
    speakerName: String? = null,
    avatarPath: String? = null,
    avatarFallback: String = "A",
    createdAt: Long = System.currentTimeMillis(),
    alternateIndex: Int = 0,
    alternateCount: Int = 1,
    showActions: Boolean = true,
    onPrevAlt: (() -> Unit)? = null,
    onNextAlt: (() -> Unit)? = null,
    onRegenerate: (() -> Unit)? = null,
    onSaveEdit: ((String) -> Unit)? = null,
    onDelete: (() -> Unit)? = null,
    onRecallClick: (() -> Unit)? = null
) {
    val t = LocalAiTokens.current
    var isEditing by remember { mutableStateOf(false) }
    var editDraft by remember(text) { mutableStateOf(text) }

    val timeLabel = remember(createdAt) {
        SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(createdAt))
    }

    val bubbleShape = if (isUser) {
        RoundedCornerShape(topStart = 8.dp, topEnd = 8.dp, bottomStart = 8.dp, bottomEnd = 4.dp)
    } else {
        RoundedCornerShape(topStart = 3.dp, topEnd = 8.dp, bottomStart = 3.dp, bottomEnd = 8.dp)
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalArrangement = if (isUser) Arrangement.End else Arrangement.Start,
        verticalAlignment = Alignment.Top
    ) {
        if (!isUser) {
            RoundedSquareAvatar(avatarPath = avatarPath, fallbackLabel = avatarFallback, size = 30.dp, radius = 6.dp, active = true)
            Spacer(modifier = Modifier.width(10.dp))
        }

        Column(
            modifier = Modifier.weight(1f, fill = false),
            horizontalAlignment = if (isUser) Alignment.End else Alignment.Start
        ) {
            if (!isUser && !speakerName.isNullOrBlank()) {
                Text(
                    text = speakerName,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = t.accentPrimary,
                    modifier = Modifier.padding(bottom = 3.dp, start = 2.dp)
                )
            }

            if (isEditing) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    OutlinedTextField(
                        value = editDraft,
                        onValueChange = { editDraft = it },
                        modifier = Modifier.fillMaxWidth(),
                        minLines = 3,
                        maxLines = 10
                    )
                    Spacer(modifier = Modifier.height(6.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.End
                    ) {
                        TextButton(onClick = { isEditing = false }) { Text("Cancel") }
                        Spacer(modifier = Modifier.width(6.dp))
                        Button(onClick = {
                            onSaveEdit?.invoke(editDraft)
                            isEditing = false
                        }) { Text("Save") }
                    }
                }
            } else {
                Box(
                    modifier = Modifier
                        .widthIn(max = 310.dp)
                        .background(if (isUser) t.bubbleUser else t.bubbleAssistant, bubbleShape)
                        .border(1.dp, if (isUser) t.bubbleUserBorder else t.borderSubtle, bubbleShape)
                        .then(
                            if (!isUser) {
                                Modifier.drawBehind {
                                    drawLine(
                                        color = t.accentPrimary,
                                        start = Offset(1.dp.toPx(), 3.dp.toPx()),
                                        end = Offset(1.dp.toPx(), size.height - 3.dp.toPx()),
                                        strokeWidth = 2.dp.toPx()
                                    )
                                }
                            } else Modifier
                        )
                        .padding(horizontal = 14.dp, vertical = 11.dp)
                ) {
                    EditorialMessageContent(
                        raw = text,
                        isUser = isUser,
                        fontSizeSp = fontSizeSp,
                        tokens = t
                    )
                }
            }

            if (status == "INTERRUPTED") {
                Spacer(modifier = Modifier.height(4.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Koneksi terputus • ", fontSize = 11.sp, color = t.warning)
                    if (onRecallClick != null) {
                        Text(
                            text = "Recall dari Kaggle",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = t.accentPrimary,
                            modifier = Modifier.clickable { onRecallClick() }
                        )
                    }
                }
            }

            if (showActions && !isEditing) {
                if (!isUser && alternateCount > 1) {
                    Spacer(modifier = Modifier.height(5.dp))
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .background(t.bgSecondary, RoundedCornerShape(4.dp))
                            .border(1.dp, t.borderColor, RoundedCornerShape(4.dp))
                            .padding(horizontal = 4.dp, vertical = 2.dp)
                    ) {
                        Icon(
                            Icons.Default.ChevronLeft,
                            contentDescription = "Prev",
                            tint = t.textSecondary,
                            modifier = Modifier.size(16.dp).clickable { onPrevAlt?.invoke() }
                        )
                        Text(
                            text = " ${alternateIndex + 1} / $alternateCount ",
                            fontFamily = FontFamily.Monospace,
                            fontSize = 11.sp,
                            color = t.textSecondary
                        )
                        Icon(
                            Icons.Default.ChevronRight,
                            contentDescription = "Next",
                            tint = t.textSecondary,
                            modifier = Modifier.size(16.dp).clickable { onNextAlt?.invoke() }
                        )
                    }
                }

                Spacer(modifier = Modifier.height(4.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(timeLabel, fontFamily = FontFamily.Monospace, fontSize = 10.5.sp, color = t.textMuted)
                    if (!isUser && onRegenerate != null) {
                        Icon(
                            Icons.Default.Refresh,
                            contentDescription = "Regenerate",
                            tint = t.textMuted,
                            modifier = Modifier.size(14.dp).clickable { onRegenerate() }
                        )
                    }
                    if (onSaveEdit != null) {
                        Icon(
                            Icons.Default.Edit,
                            contentDescription = "Edit",
                            tint = t.textMuted,
                            modifier = Modifier.size(14.dp).clickable {
                                editDraft = text
                                isEditing = true
                            }
                        )
                    }
                    if (onDelete != null) {
                        Icon(
                            Icons.Default.Delete,
                            contentDescription = "Delete",
                            tint = t.danger,
                            modifier = Modifier.size(14.dp).clickable { onDelete() }
                        )
                    }
                }
            }
        }

        if (isUser) {
            Spacer(modifier = Modifier.width(10.dp))
            RoundedSquareAvatar(avatarPath = avatarPath, fallbackLabel = avatarFallback, size = 30.dp, radius = 6.dp, active = false)
        }
    }
}

@Composable
private fun EditorialMessageContent(
    raw: String,
    isUser: Boolean,
    fontSizeSp: Int,
    tokens: AiThemeTokens
) {
    val clipboard = LocalClipboardManager.current
    val codeRegex = remember { Regex("```(\\w*)\\n([\\s\\S]*?)```") }
    val matches = remember(raw) { codeRegex.findAll(raw).toList() }

    if (matches.isEmpty()) {
        val styled = remember(raw, tokens.textPrimary, isUser) {
            parseEditorialRoleplayText(raw, isUser, tokens)
        }
        Text(
            text = styled,
            fontFamily = if (isUser) FontFamily.SansSerif else FontFamily.Serif,
            fontSize = fontSizeSp.sp,
            lineHeight = (fontSizeSp * if (isUser) 1.58f else 1.62f).sp,
            letterSpacing = if (isUser) 0.sp else 0.003.em,
            color = tokens.textPrimary
        )
    } else {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            var last = 0
            for (m in matches) {
                if (m.range.first > last) {
                    val part = raw.substring(last, m.range.first).trim()
                    if (part.isNotEmpty()) {
                        Text(
                            text = parseEditorialRoleplayText(part, isUser, tokens),
                            fontFamily = if (isUser) FontFamily.SansSerif else FontFamily.Serif,
                            fontSize = fontSizeSp.sp,
                            lineHeight = (fontSizeSp * if (isUser) 1.58f else 1.62f).sp,
                            color = tokens.textPrimary
                        )
                    }
                }
                val lang = m.groupValues[1].ifBlank { "code" }
                val code = m.groupValues[2].trimEnd()
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(6.dp))
                        .background(tokens.bgPrimary)
                        .border(1.dp, tokens.borderColor, RoundedCornerShape(6.dp))
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(tokens.bgSecondary)
                            .padding(horizontal = 10.dp, vertical = 4.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(lang, fontFamily = FontFamily.Monospace, fontSize = 11.sp, color = tokens.textMuted)
                        Text(
                            text = "Copy",
                            fontSize = 11.sp,
                            color = tokens.textSecondary,
                            modifier = Modifier.clickable { clipboard.setText(AnnotatedString(code)) }
                        )
                    }
                    Text(
                        text = code,
                        fontFamily = FontFamily.Monospace,
                        fontSize = 12.5.sp,
                        lineHeight = 18.sp,
                        color = tokens.textPrimary,
                        modifier = Modifier.padding(10.dp)
                    )
                }
                last = m.range.last + 1
            }
            if (last < raw.length) {
                val tail = raw.substring(last).trim()
                if (tail.isNotEmpty()) {
                    Text(
                        text = parseEditorialRoleplayText(tail, isUser, tokens),
                        fontFamily = if (isUser) FontFamily.SansSerif else FontFamily.Serif,
                        fontSize = fontSizeSp.sp,
                        lineHeight = (fontSizeSp * if (isUser) 1.58f else 1.62f).sp,
                        color = tokens.textPrimary
                    )
                }
            }
        }
    }
}

private fun parseEditorialRoleplayText(input: String, isUser: Boolean, tokens: AiThemeTokens): AnnotatedString {
    val actionColor = if (isUser) tokens.actionUser else tokens.actionAssistant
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
                    pushStyle(SpanStyle(fontFamily = FontFamily.Monospace, background = tokens.bgTertiary))
                    append(token.removeSurrounding("`"))
                    pop()
                }
                token.startsWith("**") && token.endsWith("**") -> {
                    pushStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = tokens.textPrimary))
                    append(token.removeSurrounding("**"))
                    pop()
                }
                token.startsWith("*") && token.endsWith("*") -> {
                    pushStyle(SpanStyle(fontStyle = FontStyle.Italic, color = actionColor))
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
