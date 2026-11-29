package com.aichat.mobile.ui.screens

import android.graphics.BitmapFactory
import android.util.Base64
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.data.local.CharacterEntity
import com.aichat.mobile.ui.MainViewModel

@Composable
fun CharactersAndGroupsScreen(
    vm: MainViewModel,
    onOpenChat: () -> Unit
) {
    var subTab by remember { mutableIntStateOf(0) }
    val characters by vm.characters.collectAsState()
    val groups by vm.groups.collectAsState()
    val personas by vm.personas.collectAsState()

    var showCharDialog by remember { mutableStateOf(false) }
    var editingChar by remember { mutableStateOf<CharacterEntity?>(null) }
    var showGroupDialog by remember { mutableStateOf(false) }
    var showPersonaDialog by remember { mutableStateOf(false) }

    Scaffold(
        floatingActionButton = {
            FloatingActionButton(onClick = {
                when (subTab) {
                    0 -> { editingChar = null; showCharDialog = true }
                    1 -> showGroupDialog = true
                    2 -> showPersonaDialog = true
                }
            }) {
                Icon(Icons.Default.Add, contentDescription = "Tambah")
            }
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            TabRow(selectedTabIndex = subTab) {
                Tab(selected = subTab == 0, onClick = { subTab = 0 }, text = { Text("Karakter (${characters.size})") })
                Tab(selected = subTab == 1, onClick = { subTab = 1 }, text = { Text("Grup (${groups.size})") })
                Tab(selected = subTab == 2, onClick = { subTab = 2 }, text = { Text("Persona (${personas.size})") })
            }

            when (subTab) {
                0 -> LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(characters, key = { it.id }) { char ->
                        Card(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { vm.openOrStartPrivateChat(char, onOpenChat) }
                        ) {
                            Row(
                                modifier = Modifier.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                AvatarThumb(char.avatarPath, char.name)
                                Spacer(modifier = Modifier.width(12.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(char.name, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
                                    Text(
                                        char.personality.ifBlank { char.systemPrompt },
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                        fontSize = 12.sp,
                                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
                                    )
                                }
                                IconButton(onClick = { editingChar = char; showCharDialog = true }) {
                                    Icon(Icons.Default.Edit, contentDescription = "Edit")
                                }
                                IconButton(onClick = { vm.deleteCharacter(char.id) }) {
                                    Icon(Icons.Default.Delete, contentDescription = "Hapus")
                                }
                            }
                        }
                    }
                }

                1 -> LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(groups, key = { it.id }) { group ->
                        Card(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { vm.openOrStartGroupChat(group, onOpenChat) }
                        ) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                Text(group.name, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
                                Text(
                                    group.scenario.ifBlank { "Group roleplay" },
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                    fontSize = 12.sp,
                                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
                                )
                            }
                        }
                    }
                }

                2 -> LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(personas, key = { it.id }) { p ->
                        Card(modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                Text(p.name, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
                                Text(
                                    "${p.gender}${p.age?.let { " • $it thn" } ?: ""}",
                                    fontSize = 12.sp,
                                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showCharDialog) {
        CharacterEditorDialog(
            vm = vm,
            existing = editingChar,
            onDismiss = { showCharDialog = false }
        )
    }

    if (showGroupDialog) {
        GroupEditorDialog(
            characters = characters,
            onSave = { name, scenario, memberIds ->
                vm.saveGroup(name, scenario, memberIds)
                showGroupDialog = false
            },
            onDismiss = { showGroupDialog = false }
        )
    }

    if (showPersonaDialog) {
        PersonaEditorDialog(
            onSave = { name, gender, age ->
                vm.savePersona(name, gender, age)
                showPersonaDialog = false
            },
            onDismiss = { showPersonaDialog = false }
        )
    }
}

@Composable
fun AvatarThumb(avatarPath: String?, name: String) {
    val bmp = remember(avatarPath) {
        if (avatarPath != null && avatarPath.startsWith("data:image")) {
            runCatching {
                val b64 = avatarPath.substringAfter("base64,")
                val bytes = Base64.decode(b64, Base64.DEFAULT)
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
            }.getOrNull()
        } else null
    }

    if (bmp != null) {
        Image(
            bitmap = bmp,
            contentDescription = name,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(48.dp).clip(CircleShape)
        )
    } else {
        Box(
            modifier = Modifier
                .size(48.dp)
                .clip(CircleShape)
                .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.25f)),
            contentAlignment = Alignment.Center
        ) {
            Text(name.take(1).uppercase(), fontWeight = FontWeight.Bold, fontSize = 18.sp)
        }
    }
}

@Composable
private fun CharacterEditorDialog(
    vm: MainViewModel,
    existing: CharacterEntity?,
    onDismiss: () -> Unit
) {
    var name by remember { mutableStateOf(existing?.name ?: "") }
    var avatarUrl by remember { mutableStateOf(existing?.avatarPath ?: "") }
    var systemPrompt by remember { mutableStateOf(existing?.systemPrompt ?: "") }
    var personality by remember { mutableStateOf(existing?.personality ?: "") }
    var firstMessage by remember { mutableStateOf(existing?.firstMessage ?: "") }
    var searchQuery by remember { mutableStateOf("") }
    val searchResults by vm.imageSearchResults.collectAsState()

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (existing == null) "Karakter Baru" else "Edit Karakter") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Nama") }, singleLine = true)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        label = { Text("Cari Avatar (${vm.configStore.imageProvider})") },
                        modifier = Modifier.weight(1f),
                        singleLine = true
                    )
                    IconButton(onClick = { if (searchQuery.isNotBlank()) vm.searchAvatarImages(searchQuery) }) {
                        Icon(Icons.Default.Search, contentDescription = "Cari")
                    }
                }
                if (searchResults.isNotEmpty()) {
                    Text("Hasil ditemukan: ${searchResults.size} (klik untuk pakai pertama)", fontSize = 11.sp)
                    TextButton(onClick = { avatarUrl = searchResults.first() }) {
                        Text("Pakai hasil #1", fontSize = 12.sp)
                    }
                }
                OutlinedTextField(value = personality, onValueChange = { personality = it }, label = { Text("Kepribadian") }, maxLines = 3)
                OutlinedTextField(value = systemPrompt, onValueChange = { systemPrompt = it }, label = { Text("System Prompt ({{user}})") }, maxLines = 3)
                OutlinedTextField(value = firstMessage, onValueChange = { firstMessage = it }, label = { Text("Pesan Pembuka") }, maxLines = 3)
            }
        },
        confirmButton = {
            Button(
                enabled = name.isNotBlank(),
                onClick = {
                    vm.saveCharacter(existing?.id, name, avatarUrl.ifBlank { null }, systemPrompt, personality, firstMessage)
                    onDismiss()
                }
            ) { Text("Simpan") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Batal") } }
    )
}

@Composable
private fun GroupEditorDialog(
    characters: List<CharacterEntity>,
    onSave: (String, String, List<String>) -> Unit,
    onDismiss: () -> Unit
) {
    var name by remember { mutableStateOf("") }
    var scenario by remember { mutableStateOf("") }
    val selectedIds = remember { mutableStateListOf<String>() }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Buat Group Chat") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Nama Grup") }, singleLine = true)
                OutlinedTextField(value = scenario, onValueChange = { scenario = it }, label = { Text("Skenario Grup") }, maxLines = 2)
                Text("Pilih Anggota:", fontWeight = FontWeight.Medium, fontSize = 13.sp)
                characters.take(6).forEach { c ->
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
                        Text(c.name, fontSize = 13.sp)
                    }
                }
            }
        },
        confirmButton = {
            Button(enabled = name.isNotBlank() && selectedIds.isNotEmpty(), onClick = {
                onSave(name, scenario, selectedIds.toList())
            }) { Text("Buat") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Batal") } }
    )
}

@Composable
private fun PersonaEditorDialog(
    onSave: (String, String, Int?) -> Unit,
    onDismiss: () -> Unit
) {
    var name by remember { mutableStateOf("") }
    var gender by remember { mutableStateOf("Male") }
    var ageText by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Persona Baru ({{user}})") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Nama Persona") }, singleLine = true)
                OutlinedTextField(value = gender, onValueChange = { gender = it }, label = { Text("Gender") }, singleLine = true)
                OutlinedTextField(value = ageText, onValueChange = { ageText = it }, label = { Text("Usia (opsional)") }, singleLine = true)
            }
        },
        confirmButton = {
            Button(enabled = name.isNotBlank(), onClick = {
                onSave(name, gender, ageText.toIntOrNull())
            }) { Text("Simpan") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Batal") } }
    )
}
