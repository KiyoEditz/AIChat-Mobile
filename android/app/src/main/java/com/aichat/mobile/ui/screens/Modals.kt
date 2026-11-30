package com.aichat.mobile.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.data.local.CharacterEntity
import com.aichat.mobile.data.local.ChatSessionEntity
import com.aichat.mobile.ui.MainViewModel
import com.aichat.mobile.ui.components.RoundedSquareAvatar
import com.aichat.mobile.ui.theme.LocalAiTokens
import org.json.JSONArray

@Composable
fun CharacterEditorModal(
    vm: MainViewModel,
    existing: CharacterEntity?,
    onDismiss: () -> Unit
) {
    val t = LocalAiTokens.current
    var name by remember { mutableStateOf(existing?.name ?: "") }
    var gender by remember { mutableStateOf(existing?.gender ?: "") }
    var age by remember { mutableStateOf(existing?.age ?: "") }
    var avatarPath by remember { mutableStateOf(existing?.avatarPath ?: "") }
    var personality by remember { mutableStateOf(existing?.personality ?: "") }
    var scenario by remember { mutableStateOf(existing?.scenario ?: "") }
    var firstMessage by remember { mutableStateOf(existing?.firstMessage ?: "") }
    var exampleDialogue by remember { mutableStateOf(existing?.exampleDialogue ?: "") }
    var systemPrompt by remember { mutableStateOf(existing?.systemPrompt ?: "") }
    var showSearch by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }
    val searchResults by vm.imageSearchResults.collectAsState()

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = t.bgSecondary,
        title = {
            Text(
                if (existing == null) "Create New Character" else "Edit Character",
                color = t.textPrimary,
                fontWeight = FontWeight.Bold
            )
        },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    RoundedSquareAvatar(
                        avatarPath = avatarPath.ifBlank { null },
                        fallbackLabel = name.ifBlank { "C" },
                        size = 54.dp,
                        radius = 8.dp
                    )
                    Column(modifier = Modifier.weight(1f)) {
                        OutlinedTextField(
                            value = name,
                            onValueChange = { name = it },
                            label = { Text("Character Name") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = gender,
                        onValueChange = { gender = it },
                        label = { Text("Gender") },
                        placeholder = { Text("male / female") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    OutlinedTextField(
                        value = age,
                        onValueChange = { age = it },
                        label = { Text("Age") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                }

                TextButton(onClick = { showSearch = !showSearch }) {
                    Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(modifier = Modifier.width(6.dp))
                    Text("Search Avatar (${vm.configStore.imageProvider.uppercase()})")
                }

                if (showSearch) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OutlinedTextField(
                            value = searchQuery,
                            onValueChange = { searchQuery = it },
                            placeholder = { Text("Search keyword...") },
                            singleLine = true,
                            modifier = Modifier.weight(1f)
                        )
                        OutlinedButton(onClick = { if (searchQuery.isNotBlank()) vm.searchAvatarImages(searchQuery) }) {
                            Text("Search")
                        }
                    }
                    if (searchResults.isNotEmpty()) {
                        TextButton(onClick = { avatarPath = searchResults.first() }) {
                            Text("Use This Image (1 / ${searchResults.size})")
                        }
                    }
                }

                OutlinedTextField(
                    value = personality,
                    onValueChange = { personality = it },
                    label = { Text("Personality & Description") },
                    maxLines = 4,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = scenario,
                    onValueChange = { scenario = it },
                    label = { Text("Scenario / Setting") },
                    maxLines = 3,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = firstMessage,
                    onValueChange = { firstMessage = it },
                    label = { Text("First Message") },
                    maxLines = 3,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = exampleDialogue,
                    onValueChange = { exampleDialogue = it },
                    label = { Text("Example Dialogue (optional)") },
                    maxLines = 3,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = systemPrompt,
                    onValueChange = { systemPrompt = it },
                    label = { Text("Additional System Prompt (optional)") },
                    maxLines = 3,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        },
        confirmButton = {
            Button(
                enabled = name.isNotBlank(),
                colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
                onClick = {
                    vm.saveCharacter(
                        id = existing?.id,
                        name = name,
                        gender = gender,
                        age = age,
                        avatarPath = avatarPath.ifBlank { null },
                        systemPrompt = systemPrompt,
                        personality = personality,
                        scenario = scenario,
                        firstMessage = firstMessage,
                        exampleDialogue = exampleDialogue
                    )
                    onDismiss()
                }
            ) { Text("Save Character") }
        },
        dismissButton = {
            Row {
                if (existing != null) {
                    TextButton(onClick = {
                        vm.deleteCharacter(existing.id)
                        onDismiss()
                    }) { Text("Delete", color = t.danger) }
                }
                TextButton(onClick = onDismiss) { Text("Cancel") }
            }
        }
    )
}

@Composable
fun GroupEditorModal(
    characters: List<CharacterEntity>,
    onSave: (String, String, List<String>) -> Unit,
    onDismiss: () -> Unit
) {
    val t = LocalAiTokens.current
    var name by remember { mutableStateOf("") }
    var scenario by remember { mutableStateOf("") }
    var filter by remember { mutableStateOf("") }
    val selectedIds = remember { mutableStateListOf<String>() }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = t.bgSecondary,
        title = { Text("Create New Group", color = t.textPrimary, fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Group Name") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = scenario, onValueChange = { scenario = it }, label = { Text("Room Scenario / Setting") }, maxLines = 2, modifier = Modifier.fillMaxWidth())
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Select Character Members", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
                    Text("${selectedIds.size} selected", fontSize = 12.sp, color = t.accentPrimary)
                }
                OutlinedTextField(
                    value = filter,
                    onValueChange = { filter = it },
                    placeholder = { Text("Filter characters...") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                characters.filter { it.name.contains(filter, ignoreCase = true) }.take(10).forEach { c ->
                    val checked = selectedIds.contains(c.id)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().clickable {
                            if (checked) selectedIds.remove(c.id) else selectedIds.add(c.id)
                        }
                    ) {
                        Checkbox(checked = checked, onCheckedChange = {
                            if (it) selectedIds.add(c.id) else selectedIds.remove(c.id)
                        })
                        Text(c.name, fontSize = 13.sp, color = t.textPrimary)
                    }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = name.isNotBlank() && selectedIds.isNotEmpty(),
                colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
                onClick = { onSave(name, scenario, selectedIds.toList()) }
            ) { Text("Save Group") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
fun MemoryEditorModal(
    vm: MainViewModel,
    session: ChatSessionEntity,
    targetName: String,
    onManagePersonas: () -> Unit,
    onDismiss: () -> Unit
) {
    val t = LocalAiTokens.current
    val memory by vm.activeMemory.collectAsState()
    val personas by vm.personas.collectAsState()

    val initialFacts = remember(memory) {
        runCatching {
            val arr = JSONArray(memory?.factsJson ?: "[]")
            List(arr.length()) { arr.optString(it) }.filter { it.isNotBlank() }
        }.getOrDefault(emptyList())
    }
    val initialEvents = remember(memory) {
        runCatching {
            val arr = JSONArray(memory?.eventsJson ?: "[]")
            List(arr.length()) { arr.optString(it) }.filter { it.isNotBlank() }
        }.getOrDefault(emptyList())
    }

    val draftFacts = remember(initialFacts) { mutableStateListOf<String>().apply { addAll(initialFacts) } }
    val draftEvents = remember(initialEvents) { mutableStateListOf<String>().apply { addAll(initialEvents) } }
    var draftSummary by remember(memory) { mutableStateOf(memory?.summary ?: "") }
    var draftPersonaId by remember(memory, personas) {
        mutableStateOf(memory?.activePersonaId ?: personas.firstOrNull()?.id)
    }
    var newFact by remember { mutableStateOf("") }
    var newEvent by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = t.bgSecondary,
        title = { Text("Memory — $targetName", color = t.textPrimary, fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                // 1. Remembered Facts
                Text("Remembered Facts", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
                draftFacts.forEach { f ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(t.bgPrimary, RoundedCornerShape(6.dp))
                            .border(1.dp, t.borderColor, RoundedCornerShape(6.dp))
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(f, fontSize = 12.sp, color = t.textPrimary, modifier = Modifier.weight(1f))
                        Icon(
                            Icons.Default.Close,
                            contentDescription = "Remove",
                            tint = t.textMuted,
                            modifier = Modifier.size(16.dp).clickable { draftFacts.remove(f) }
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(
                        value = newFact,
                        onValueChange = { newFact = it },
                        placeholder = { Text("Add new fact...") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    OutlinedButton(onClick = {
                        if (newFact.isNotBlank()) {
                            draftFacts.add(newFact.trim())
                            newFact = ""
                        }
                    }) { Text("+ Add") }
                }

                HorizontalDivider(color = t.borderColor)

                // 2. User Persona (Draft-Safe + Manage in Settings)
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("User Persona", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary, modifier = Modifier.weight(1f))
                    Text(
                        "Manage in Settings",
                        fontSize = 12.sp,
                        color = t.accentPrimary,
                        modifier = Modifier.clickable {
                            onDismiss()
                            onManagePersonas()
                        }
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    personas.forEach { p ->
                        val selected = p.id == draftPersonaId
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(if (selected) t.accentGlow else t.bgPrimary, RoundedCornerShape(8.dp))
                                .border(1.dp, if (selected) t.accentPrimary else t.borderColor, RoundedCornerShape(8.dp))
                                .clickable { draftPersonaId = p.id }
                                .padding(10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(p.name, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = t.textPrimary, modifier = Modifier.weight(1f))
                            Text("${p.gender}${p.age?.let { " • $it" } ?: ""}", fontSize = 11.5.sp, color = t.textSecondary)
                        }
                    }
                }

                HorizontalDivider(color = t.borderColor)

                // 3. Important Events
                Text("Important Events", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
                draftEvents.forEach { ev ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(t.bgPrimary, RoundedCornerShape(6.dp))
                            .border(1.dp, t.borderColor, RoundedCornerShape(6.dp))
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(ev, fontSize = 12.sp, color = t.textPrimary, modifier = Modifier.weight(1f))
                        Icon(
                            Icons.Default.Close,
                            contentDescription = "Remove",
                            tint = t.textMuted,
                            modifier = Modifier.size(16.dp).clickable { draftEvents.remove(ev) }
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(
                        value = newEvent,
                        onValueChange = { newEvent = it },
                        placeholder = { Text("Add event...") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    OutlinedButton(onClick = {
                        if (newEvent.isNotBlank()) {
                            draftEvents.add(newEvent.trim())
                            newEvent = ""
                        }
                    }) { Text("+ Add") }
                }

                HorizontalDivider(color = t.borderColor)

                // 4. Chat Summaries
                Text("Chat Summaries", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
                OutlinedTextField(
                    value = draftSummary,
                    onValueChange = { draftSummary = it },
                    placeholder = { Text("Conversation summary...") },
                    maxLines = 4,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedButton(
                    onClick = { vm.summarizeActiveMemory() },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text("AI Summarize Chat")
                }
            }
        },
        confirmButton = {
            Button(
                colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
                onClick = {
                    vm.saveFullMemory(draftFacts.toList(), draftEvents.toList(), draftSummary, draftPersonaId)
                    onDismiss()
                }
            ) { Text("Save Memory") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}
