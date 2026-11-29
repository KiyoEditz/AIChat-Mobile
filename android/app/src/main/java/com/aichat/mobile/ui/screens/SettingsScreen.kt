package com.aichat.mobile.ui.screens

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.platform.LocalContext
import com.aichat.mobile.data.sync.NetworkSyncManager
import com.aichat.mobile.data.sync.SyncQrPayload
import com.aichat.mobile.ui.MainViewModel

@Composable
fun SettingsScreen(
    vm: MainViewModel,
    onThemeChanged: (String) -> Unit
) {
    var settingsTab by remember { mutableIntStateOf(0) }
    val tabs = listOf("Kaggle", "Sync QR", "Tampilan", "Aksesibilitas", ".AIPack", "Notifikasi")

    Column(modifier = Modifier.fillMaxSize()) {
        ScrollableTabRow(selectedTabIndex = settingsTab, edgePadding = 8.dp) {
            tabs.forEachIndexed { index, title ->
                Tab(
                    selected = settingsTab == index,
                    onClick = { settingsTab = index },
                    text = { Text(title, fontSize = 12.sp) }
                )
            }
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(16.dp)
        ) {
            when (settingsTab) {
                0 -> KaggleSettingsSection(vm)
                1 -> SyncQrSection(vm)
                2 -> AppearanceSection(vm, onThemeChanged)
                3 -> AccessibilitySection(vm)
                4 -> AiPackSection(vm)
                5 -> NotificationsSection(vm)
            }
        }
    }
}

@Composable
fun KaggleSettingsSection(vm: MainViewModel) {
    val store = vm.configStore
    var baseUrl by remember { mutableStateOf(store.baseUrl) }
    var apiKey by remember { mutableStateOf(store.apiKey) }
    var kaggleUser by remember { mutableStateOf(store.kaggleUsername) }
    var kaggleKey by remember { mutableStateOf(store.kaggleKey) }

    Text("Kaggle-Only Remote & Tunnel", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = baseUrl,
        onValueChange = { baseUrl = it; store.baseUrl = it },
        label = { Text("Cloudflare Tunnel URL") },
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = apiKey,
        onValueChange = { apiKey = it; store.apiKey = it },
        label = { Text("Gateway API Key") },
        visualTransformation = PasswordVisualTransformation(),
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(12.dp))
    OutlinedTextField(
        value = kaggleUser,
        onValueChange = { kaggleUser = it; store.kaggleUsername = it },
        label = { Text("Kaggle Username") },
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = kaggleKey,
        onValueChange = { kaggleKey = it; store.kaggleKey = it },
        label = { Text("Kaggle API Key") },
        visualTransformation = PasswordVisualTransformation(),
        modifier = Modifier.fillMaxWidth()
    )
    val ctx = LocalContext.current
    val kaggleJsonLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            val raw = ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
            if (raw != null) {
                vm.importKaggleJson(raw)
                kaggleUser = store.kaggleUsername
                kaggleKey = store.kaggleKey
            }
        }
    }

    Spacer(modifier = Modifier.height(12.dp))
    Button(onClick = { vm.fetchKaggleTunnel() }, modifier = Modifier.fillMaxWidth()) {
        Text("Ambil Tunnel Otomatis dari Kaggle")
    }
    Spacer(modifier = Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
        OutlinedButton(
            onClick = { kaggleJsonLauncher.launch(arrayOf("application/json", "*/*")) },
            modifier = Modifier.weight(1f)
        ) {
            Text("Import kaggle.json", fontSize = 12.sp)
        }
        OutlinedButton(
            onClick = { vm.shutdownKaggleKernel() },
            modifier = Modifier.weight(1f)
        ) {
            Text("Shutdown Kernel", fontSize = 12.sp)
        }
    }
}

@Composable
fun SyncQrSection(vm: MainViewModel) {
    val payload by vm.syncQrPayload.collectAsState()
    var manualQrInput by remember { mutableStateOf("") }

    Text("Sync via Network & QR", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = { vm.startSyncReceiver() }) {
            Text("Buka Penerima (Buat QR)")
        }
        if (payload != null) {
            OutlinedButton(onClick = { vm.stopSyncReceiver() }) {
                Text("Tutup")
            }
        }
    }
    payload?.let { p ->
        val qrBitmap = remember(p) { NetworkSyncManager.generateQrBitmap(p, sizePx = 720) }
        Spacer(modifier = Modifier.height(12.dp))
        Text("Endpoint: ${p.url}", fontSize = 12.sp)
        Spacer(modifier = Modifier.height(8.dp))
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color.White)
                .padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Image(
                bitmap = qrBitmap.asImageBitmap(),
                contentDescription = "Sync QR Code",
                modifier = Modifier.size(250.dp)
            )
        }
    }
    Spacer(modifier = Modifier.height(16.dp))
    Text("Mode Pengirim (Tempel JSON QR / Hasil Scan):", fontWeight = FontWeight.Medium)
    Spacer(modifier = Modifier.height(6.dp))
    OutlinedTextField(
        value = manualQrInput,
        onValueChange = { manualQrInput = it },
        label = { Text("Payload QR JSON") },
        modifier = Modifier.fillMaxWidth(),
        maxLines = 3
    )
    Spacer(modifier = Modifier.height(8.dp))
    Button(
        enabled = manualQrInput.isNotBlank(),
        onClick = { vm.sendSyncToQrJson(manualQrInput) },
        modifier = Modifier.fillMaxWidth()
    ) {
        Text("Kirim Data (Cek Diff SHA-256)")
    }
}

@Composable
fun AppearanceSection(vm: MainViewModel, onThemeChanged: (String) -> Unit) {
    val store = vm.configStore
    var mode by remember { mutableStateOf(store.themeMode) }
    var selectedLang by remember { mutableStateOf(store.uiLanguageCode) }
    val langs = listOf("ID", "EN", "JP", "KO", "ZH", "AR", "DE", "ES", "FR", "HI", "PT", "RU")

    Text("Tampilan & 12 Bahasa UI", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(10.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf("system" to "System", "dark" to "Dark", "light" to "Light").forEach { (key, label) ->
            FilterChip(
                selected = mode == key,
                onClick = {
                    mode = key
                    store.themeMode = key
                    onThemeChanged(key)
                },
                label = { Text(label) }
            )
        }
    }
    Spacer(modifier = Modifier.height(14.dp))
    Text("Bahasa Antarmuka (12 Bahasa):", fontWeight = FontWeight.Medium)
    Spacer(modifier = Modifier.height(6.dp))
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        langs.take(6).forEach { code ->
            FilterChip(
                selected = selectedLang == code,
                onClick = { selectedLang = code; store.uiLanguageCode = code },
                label = { Text(code, fontSize = 11.sp) }
            )
        }
    }
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        langs.drop(6).forEach { code ->
            FilterChip(
                selected = selectedLang == code,
                onClick = { selectedLang = code; store.uiLanguageCode = code },
                label = { Text(code, fontSize = 11.sp) }
            )
        }
    }
}

@Composable
fun AccessibilitySection(vm: MainViewModel) {
    val store = vm.configStore
    var autoTranslate by remember { mutableStateOf(store.autoTranslateUiEnabled) }
    var provider by remember { mutableStateOf(store.imageProvider) }

    Text("Accessibility", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(12.dp))
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text("Auto-Translate UI (Package)", fontWeight = FontWeight.Medium)
            Text("Menerjemahkan UI otomatis dari package bahasa yang ada", fontSize = 12.sp)
        }
        Switch(
            checked = autoTranslate,
            onCheckedChange = {
                autoTranslate = it
                store.autoTranslateUiEnabled = it
            }
        )
    }
    Spacer(modifier = Modifier.height(16.dp))
    Text("Image Search Provider (Default: Pinterest)", fontWeight = FontWeight.Medium)
    Spacer(modifier = Modifier.height(6.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = { provider = "pinterest"; store.imageProvider = "pinterest" }) {
            Text(if (provider == "pinterest") "Pinterest ✓" else "Pinterest")
        }
        Button(onClick = { provider = "wikimedia"; store.imageProvider = "wikimedia" }) {
            Text(if (provider == "wikimedia") "Wikimedia ✓" else "Wikimedia")
        }
    }
}

@Composable
fun AiPackSection(vm: MainViewModel) {
    var password by remember { mutableStateOf("") }

    val exportLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/octet-stream")
    ) { uri ->
        if (uri != null) vm.exportAiPackToUri(uri, password.ifBlank { null })
    }

    val importLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) vm.importAiPackFromUri(uri, password.ifBlank { null })
    }

    Text("Export / Import .AIPack", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = password,
        onValueChange = { password = it },
        label = { Text("Sandi Enkripsi AES-256 (Opsional — Selalu Aktif)") },
        visualTransformation = PasswordVisualTransformation(),
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(12.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = { exportLauncher.launch("aichat_backup.aipack") }) {
            Text("Export .AIPack")
        }
        Button(onClick = { importLauncher.launch(arrayOf("*/*")) }) {
            Text("Import .AIPack")
        }
    }
}

@Composable
fun NotificationsSection(vm: MainViewModel) {
    val items by vm.notifications.collectAsState()
    Text("Notifikasi & Pesan Dev", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        items.forEach { n ->
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(16.dp)) {
                    Text(
                        "${n.type} • ${n.publishedAt}",
                        fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.primary,
                        fontWeight = FontWeight.Bold
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(n.title, fontWeight = FontWeight.SemiBold)
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(n.body, fontSize = 13.sp)
                }
            }
        }
    }
}
