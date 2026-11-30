package com.aichat.mobile.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.AddComment
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.ui.MainViewModel
import com.aichat.mobile.ui.components.ChatBubble
import com.aichat.mobile.ui.components.RoundedSquareAvatar
import com.aichat.mobile.ui.theme.LocalAiTokens
import org.json.JSONArray

@Composable
fun ChatScreen(
    vm: MainViewModel,
    onOpenDrawer: () -> Unit,
    onManagePersonas: () -> Unit
) {
    val t = LocalAiTokens.current
    val session by vm.activeSession.collectAsState()
    val messages by vm.activeMessages.collectAsState()
    val characters by vm.characters.collectAsState()
    val groups by vm.groups.collectAsState()
    val personas by vm.personas.collectAsState()
    val isGenerating by vm.isGenerating.collectAsState()
    val isConnected by vm.isConnected.collectAsState()

    var inputText by remember { mutableStateOf("") }
    var showEditChar by remember { mutableStateOf(false) }
    var showMemoryModal by remember { mutableStateOf(false) }
    var activeGroupSpeakerId by remember { mutableStateOf<String?>(null) }

    val listState = rememberLazyListState()
    val charMap = remember(characters) { characters.associateBy { it.id } }

    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) {
            listState.animateScrollToItem(messages.lastIndex)
        }
    }

    val currentSession = session ?: return
    val currentChar = if (currentSession.type == "private") charMap[currentSession.targetId] else null
    val currentGroup = if (currentSession.type == "group") groups.firstOrNull { it.id == currentSession.targetId } else null
    val headerTitle = currentChar?.name ?: currentGroup?.name ?: currentSession.title
    val userName = personas.firstOrNull()?.name ?: "User"

    val groupMembers = remember(currentGroup, characters) {
        if (currentGroup == null) emptyList()
        else runCatching {
            val arr = JSONArray(currentGroup.memberIdsJson)
            List(arr.length()) { arr.optString(it) }.mapNotNull { charMap[it] }
        }.getOrDefault(emptyList())
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(t.bgPrimary)
    ) {
        // Chat Header (56dp, bgSecondary, exact web top-right order: New Chat -> Edit -> Memory)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(56.dp)
                .background(t.bgSecondary)
                .border(0.5.dp, t.borderColor)
                .padding(horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onOpenDrawer, modifier = Modifier.size(36.dp)) {
                Icon(Icons.Default.Menu, contentDescription = "Menu", tint = t.textSecondary)
            }
            Spacer(modifier = Modifier.width(6.dp))
            RoundedSquareAvatar(
                avatarPath = currentChar?.avatarPath,
                fallbackLabel = headerTitle,
                size = 34.dp,
                radius = 6.dp,
                active = true
            )
            Spacer(modifier = Modifier.width(10.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = headerTitle,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = t.textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = if (isGenerating) "typing..." else if (isConnected) "Online" else "Offline",
                    fontSize = 11.sp,
                    color = t.textMuted
                )
            }
            // Exact order from AI Chat/public/index.html: New Chat -> Edit Character -> View Memory
            IconButton(onClick = { vm.createNewChatForActive() }, modifier = Modifier.size(36.dp)) {
                Icon(Icons.Default.AddComment, contentDescription = "New Chat", tint = t.textSecondary, modifier = Modifier.size(19.dp))
            }
            if (currentChar != null) {
                IconButton(onClick = { showEditChar = true }, modifier = Modifier.size(36.dp)) {
                    Icon(Icons.Default.Edit, contentDescription = "Edit Character", tint = t.textSecondary, modifier = Modifier.size(19.dp))
                }
            }
            IconButton(onClick = { showMemoryModal = true }, modifier = Modifier.size(36.dp)) {
                Icon(Icons.Default.Schedule, contentDescription = "View Memory", tint = t.textSecondary, modifier = Modifier.size(19.dp))
            }
        }

        // Messages Stream
        LazyColumn(
            state = listState,
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
            contentPadding = PaddingValues(vertical = 12.dp)
        ) {
            items(messages, key = { it.id }) { msg ->
                val isUser = msg.role == "user"
                val alts = vm.repository.parseAlternates(msg.alternatesJson)
                val text = alts.getOrElse(msg.activeAlternateIdx) { alts.firstOrNull().orEmpty() }
                val speakerChar = msg.speakerId?.let { charMap[it] } ?: currentChar

                ChatBubble(
                    text = text,
                    isUser = isUser,
                    status = msg.status,
                    fontSizeSp = vm.configStore.chatFontSizeSp,
                    speakerName = if (!isUser && currentSession.type == "group") speakerChar?.name else null,
                    avatarPath = if (isUser) null else speakerChar?.avatarPath,
                    avatarFallback = if (isUser) userName else (speakerChar?.name ?: headerTitle),
                    createdAt = msg.createdAt,
                    alternateIndex = msg.activeAlternateIdx,
                    alternateCount = alts.size,
                    onPrevAlt = if (msg.activeAlternateIdx > 0) ({ vm.switchAlternate(msg, -1) }) else null,
                    onNextAlt = if (msg.activeAlternateIdx < alts.lastIndex) ({ vm.switchAlternate(msg, 1) }) else null,
                    onRegenerate = if (!isUser && !isGenerating) ({ vm.regenerateMessage(msg) }) else null,
                    onSaveEdit = { newText -> vm.editMessage(msg, newText) },
                    onDelete = { vm.deleteMessage(msg.id) },
                    onRecallClick = if (msg.status == "INTERRUPTED") ({ vm.recallMessage(msg) }) else null
                )
            }
        }

        // Typing indicator & Group Speaker Bar
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 8.dp)
        ) {
            if (isGenerating) {
                Text(
                    text = "● ● ●  typing...",
                    fontSize = 12.sp,
                    color = t.textSecondary,
                    modifier = Modifier.padding(start = 8.dp, bottom = 6.dp)
                )
            }

            if (currentSession.type == "group" && groupMembers.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    LazyRow(
                        modifier = Modifier.weight(1f),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        items(groupMembers) { c ->
                            val sel = (activeGroupSpeakerId ?: groupMembers.first().id) == c.id
                            FilterChip(
                                selected = sel,
                                onClick = {
                                    activeGroupSpeakerId = c.id
                                    inputText = "$inputText@${c.name} ".trimStart()
                                },
                                label = { Text("@${c.name}", fontSize = 11.5.sp) }
                            )
                        }
                    }
                    Spacer(modifier = Modifier.width(6.dp))
                    OutlinedButton(
                        enabled = !isGenerating,
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                        onClick = {
                            val speaker = groupMembers.firstOrNull { it.id == activeGroupSpeakerId } ?: groupMembers.first()
                            vm.triggerGroupManualTurn(speaker)
                        }
                    ) {
                        Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(14.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Take Turn", fontSize = 11.5.sp)
                    }
                }
            }

            // Composer (matches .chat-input-form in styles.css)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(t.bgSecondary, RoundedCornerShape(12.dp))
                    .border(1.dp, t.borderColor, RoundedCornerShape(12.dp))
                    .padding(start = 12.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
                verticalAlignment = Alignment.Bottom
            ) {
                TextField(
                    value = inputText,
                    onValueChange = { inputText = it },
                    placeholder = { Text("Type a message...", color = t.textMuted, fontSize = 14.5.sp) },
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = t.bgSecondary,
                        unfocusedContainerColor = t.bgSecondary,
                        focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                        unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                        focusedTextColor = t.textPrimary,
                        unfocusedTextColor = t.textPrimary
                    ),
                    maxLines = 5,
                    modifier = Modifier.weight(1f)
                )
                Spacer(modifier = Modifier.width(6.dp))
                Box(
                    modifier = Modifier
                        .padding(bottom = 6.dp)
                        .size(34.dp)
                        .background(
                            if (!isGenerating && inputText.isNotBlank()) t.accentPrimary else t.accentPrimary.copy(alpha = 0.35f),
                            RoundedCornerShape(6.dp)
                        )
                        .clickable(enabled = !isGenerating && inputText.isNotBlank()) {
                            val toSend = inputText
                            inputText = ""
                            vm.sendUserMessage(toSend)
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Send", tint = t.textOnAccent, modifier = Modifier.size(16.dp))
                }
            }
        }
    }

    if (showEditChar && currentChar != null) {
        CharacterEditorModal(vm = vm, existing = currentChar, onDismiss = { showEditChar = false })
    }

    if (showMemoryModal) {
        MemoryEditorModal(
            vm = vm,
            session = currentSession,
            targetName = headerTitle,
            onManagePersonas = onManagePersonas,
            onDismiss = { showMemoryModal = false }
        )
    }
}
