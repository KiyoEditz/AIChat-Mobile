package com.aichat.mobile.ui.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Psychology
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.data.local.MessageEntity
import com.aichat.mobile.ui.MainViewModel
import com.aichat.mobile.ui.components.ChatBubble

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatScreen(vm: MainViewModel) {
    val session by vm.activeSession.collectAsState()
    val messages by vm.activeMessages.collectAsState()
    val characters by vm.characters.collectAsState()
    val personas by vm.personas.collectAsState()
    val isGenerating by vm.isGenerating.collectAsState()
    val sampler by vm.samplerConfig.collectAsState()

    var inputText by remember { mutableStateOf("") }
    var editingMsg by remember { mutableStateOf<MessageEntity?>(null) }
    var showMemorySheet by remember { mutableStateOf(false) }
    var showSamplerSheet by remember { mutableStateOf(false) }
    var showTurnSheet by remember { mutableStateOf(false) }

    val listState = rememberLazyListState()
    val charMap = remember(characters) { characters.associateBy { it.id } }

    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) {
            listState.animateScrollToItem(messages.lastIndex)
        }
    }

    if (session == null) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("Pilih Karakter atau Grup di tab Karakter untuk mulai mengobrol.")
        }
        return
    }

    Column(modifier = Modifier.fillMaxSize()) {
        TopAppBar(
            title = {
                Column {
                    Text(session?.title ?: "Chat", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                    if (isGenerating) {
                        Text("Sedang mengetik...", fontSize = 11.sp, color = MaterialTheme.colorScheme.primary)
                    }
                }
            },
            actions = {
                if (session?.type == "group") {
                    TextButton(onClick = { showTurnSheet = true }, enabled = !isGenerating) {
                        Text("Giliran", fontSize = 12.sp)
                    }
                }
                IconButton(onClick = { showMemorySheet = true }) {
                    Icon(Icons.Default.Psychology, contentDescription = "Memori & Persona")
                }
                IconButton(onClick = { showSamplerSheet = true }) {
                    Icon(Icons.Default.Tune, contentDescription = "Sampler DRY")
                }
            }
        )

        LazyColumn(
            state = listState,
            modifier = Modifier.weight(1f).fillMaxWidth(),
            contentPadding = PaddingValues(vertical = 8.dp)
        ) {
            items(messages, key = { it.id }) { msg ->
                val isUser = msg.role == "user"
                val alts = vm.repository.parseAlternates(msg.alternatesJson)
                val text = alts.getOrElse(msg.activeAlternateIdx) { alts.firstOrNull().orEmpty() }
                val speakerName = if (!isUser && session?.type == "group") {
                    charMap[msg.speakerId]?.name
                } else null

                Column {
                    ChatBubble(
                        text = text,
                        isUser = isUser,
                        status = msg.status,
                        fontSizeSp = vm.configStore.chatFontSizeSp,
                        speakerName = speakerName,
                        onRecallClick = { vm.recallMessage(msg) }
                    )

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp),
                        horizontalArrangement = if (isUser) Arrangement.End else Arrangement.Start,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        if (!isUser && alts.size > 1) {
                            IconButton(onClick = { vm.switchAlternate(msg, -1) }, modifier = Modifier.size(28.dp)) {
                                Icon(Icons.Default.ChevronLeft, contentDescription = "Prev", modifier = Modifier.size(16.dp))
                            }
                            Text("${msg.activeAlternateIdx + 1}/${alts.size}", fontSize = 11.sp)
                            IconButton(onClick = { vm.switchAlternate(msg, 1) }, modifier = Modifier.size(28.dp)) {
                                Icon(Icons.Default.ChevronRight, contentDescription = "Next", modifier = Modifier.size(16.dp))
                            }
                        }
                        if (!isUser && !isGenerating) {
                            IconButton(onClick = { vm.regenerateMessage(msg) }, modifier = Modifier.size(28.dp)) {
                                Icon(Icons.Default.Refresh, contentDescription = "Regenerate", modifier = Modifier.size(15.dp))
                            }
                        }
                        // Edit & Hapus tetap aktif meskipun generasi sedang berjalan
                        IconButton(onClick = { editingMsg = msg }, modifier = Modifier.size(28.dp)) {
                            Icon(Icons.Default.Edit, contentDescription = "Edit", modifier = Modifier.size(15.dp))
                        }
                        IconButton(onClick = { vm.deleteMessage(msg.id) }, modifier = Modifier.size(28.dp)) {
                            Icon(Icons.Default.Delete, contentDescription = "Hapus", modifier = Modifier.size(15.dp))
                        }
                    }
                }
            }
        }

        // @Mention helper chips for Group Chat
        if (session?.type == "group" && characters.isNotEmpty()) {
            LazyRow(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                items(characters) { c ->
                    AssistChip(
                        onClick = { inputText = "$inputText@${c.name} ".trimStart() },
                        label = { Text("@${c.name}", fontSize = 11.sp) }
                    )
                }
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            OutlinedTextField(
                value = inputText,
                onValueChange = { inputText = it },
                placeholder = { Text("Tulis pesan...") },
                modifier = Modifier.weight(1f),
                maxLines = 4
            )
            Spacer(modifier = Modifier.width(8.dp))
            IconButton(
                enabled = !isGenerating && inputText.isNotBlank(),
                onClick = {
                    val toSend = inputText
                    inputText = ""
                    vm.sendUserMessage(toSend)
                }
            ) {
                Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Kirim")
            }
        }
    }

    editingMsg?.let { target ->
        var draft by remember(target.id) { mutableStateOf(vm.repository.activeText(target)) }
        AlertDialog(
            onDismissRequest = { editingMsg = null },
            title = { Text("Edit Pesan") },
            text = {
                OutlinedTextField(value = draft, onValueChange = { draft = it }, modifier = Modifier.fillMaxWidth(), maxLines = 8)
            },
            confirmButton = {
                Button(onClick = { vm.editMessage(target, draft); editingMsg = null }) { Text("Simpan") }
            },
            dismissButton = { TextButton(onClick = { editingMsg = null }) { Text("Batal") } }
        )
    }

    if (showMemorySheet) {
        ModalBottomSheet(onDismissRequest = { showMemorySheet = false }) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Memori & Persona Aktif", fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                Button(onClick = { vm.summarizeActiveMemory() }, modifier = Modifier.fillMaxWidth()) {
                    Text("Ringkas Percakapan dengan AI")
                }
                Text("Pilih Persona untuk Sesi Ini:", fontWeight = FontWeight.Medium)
                personas.forEach { p ->
                    TextButton(onClick = {
                        vm.setActivePersonaForSession(p.id)
                        showMemorySheet = false
                    }) { Text(p.name) }
                }
                Spacer(modifier = Modifier.height(16.dp))
            }
        }
    }

    if (showSamplerSheet) {
        ModalBottomSheet(onDismissRequest = { showSamplerSheet = false }) {
            var temp by remember { mutableFloatStateOf(sampler.temperature.toFloat()) }
            var dryMult by remember { mutableFloatStateOf(sampler.dryMultiplier.toFloat()) }
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Parameter Sampling (llama-server 1:1)", fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                Text("Temperature: ${"%.2f".format(temp)}")
                Slider(value = temp, onValueChange = { temp = it }, valueRange = 0.1f..1.5f)
                Text("DRY Multiplier (Anti-Repetisi): ${"%.2f".format(dryMult)}")
                Slider(value = dryMult, onValueChange = { dryMult = it }, valueRange = 0f..2.0f)
                Button(
                    onClick = {
                        vm.updateSampler(sampler.copy(temperature = temp.toDouble(), dryMultiplier = dryMult.toDouble()))
                        showSamplerSheet = false
                    },
                    modifier = Modifier.fillMaxWidth()
                ) { Text("Terapkan Sampler") }
                Spacer(modifier = Modifier.height(16.dp))
            }
        }
    }

    if (showTurnSheet) {
        ModalBottomSheet(onDismissRequest = { showTurnSheet = false }) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Picu Giliran Karakter (Manual Turn)", fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
                characters.forEach { c ->
                    TextButton(onClick = {
                        showTurnSheet = false
                        vm.triggerGroupManualTurn(c)
                    }) { Text(c.name) }
                }
                Spacer(modifier = Modifier.height(12.dp))
            }
        }
    }
}
