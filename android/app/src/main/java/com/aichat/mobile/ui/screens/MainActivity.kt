package com.aichat.mobile.ui.screens

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Chat
import androidx.compose.material.icons.filled.People
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.data.local.AppDatabase
import com.aichat.mobile.data.local.DefaultCharacterSeeder
import com.aichat.mobile.data.local.SecureConfigStore
import com.aichat.mobile.data.sync.NetworkSyncManager
import com.aichat.mobile.data.sync.SyncQrPayload
import com.aichat.mobile.ui.components.ChatBubble
import com.aichat.mobile.ui.theme.AiChatTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val configStore = SecureConfigStore(this)
        val db = AppDatabase.getInstance(this)
        setContent {
            LaunchedEffect(Unit) {
                DefaultCharacterSeeder.seedIfEmpty(applicationContext, db)
            }
            AiChatTheme(themeMode = configStore.themeMode) {
                MainShell(configStore)
            }
        }
    }
}

@Composable
fun MainShell(configStore: SecureConfigStore) {
    var selectedTab by remember { mutableIntStateOf(0) }

    Scaffold(
        bottomBar = {
            NavigationBar {
                NavigationBarItem(
                    selected = selectedTab == 0,
                    onClick = { selectedTab = 0 },
                    icon = { Icon(Icons.Default.Chat, contentDescription = "Chat") },
                    label = { Text("Chat") }
                )
                NavigationBarItem(
                    selected = selectedTab == 1,
                    onClick = { selectedTab = 1 },
                    icon = { Icon(Icons.Default.People, contentDescription = "Characters") },
                    label = { Text("Karakter") }
                )
                NavigationBarItem(
                    selected = selectedTab == 2,
                    onClick = { selectedTab = 2 },
                    icon = { Icon(Icons.Default.Settings, contentDescription = "Settings") },
                    label = { Text("Settings") }
                )
            }
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            when (selectedTab) {
                0 -> ChatPreviewScreen(configStore)
                1 -> CharactersPlaceholderScreen()
                2 -> SettingsScreen(configStore)
            }
        }
    }
}

@Composable
fun ChatPreviewScreen(configStore: SecureConfigStore) {
    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(vertical = 8.dp)
    ) {
        item {
            ChatBubble(
                text = "*Hujan di luar mulai mereda, menyisakan embun tipis di kaca jendela.* \"Apakah kamu siap melanjutkan obrolan kita dari catatan terakhir?\"",
                isUser = false,
                speakerName = "Elena",
                fontSizeSp = configStore.chatFontSizeSp
            )
        }
        item {
            ChatBubble(
                text = "Tentu, ayo kita lanjutkan.",
                isUser = true,
                fontSizeSp = configStore.chatFontSizeSp
            )
        }
    }
}

@Composable
fun CharactersPlaceholderScreen() {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Text("Karakter & Ruang Grup", fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        Spacer(modifier = Modifier.height(8.dp))
        Text("Daftar karakter, persona ({{user}}), dan group chat akan tampil di sini dari Room SQLite.")
    }
}

@Composable
fun SettingsScreen(configStore: SecureConfigStore) {
    var settingsTab by remember { mutableIntStateOf(0) }
    val tabs = listOf("Kaggle", "Sync QR", "Aksesibilitas", ".AIPack", "Notifikasi")

    Column(modifier = Modifier.fillMaxSize()) {
        TabRow(selectedTabIndex = settingsTab) {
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
                0 -> KaggleSettingsSection(configStore)
                1 -> SyncQrSection()
                2 -> AccessibilitySection(configStore)
                3 -> AiPackSection()
                4 -> NotificationsSection()
            }
        }
    }
}

@Composable
fun KaggleSettingsSection(configStore: SecureConfigStore) {
    var baseUrl by remember { mutableStateOf(configStore.baseUrl) }
    var kaggleUser by remember { mutableStateOf(configStore.kaggleUsername) }
    var kaggleKey by remember { mutableStateOf(configStore.kaggleKey) }

    Text("Kaggle-Only Remote & Tunnel", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = baseUrl,
        onValueChange = { baseUrl = it; configStore.baseUrl = it },
        label = { Text("Cloudflare Tunnel URL") },
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = kaggleUser,
        onValueChange = { kaggleUser = it; configStore.kaggleUsername = it },
        label = { Text("Kaggle Username") },
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = kaggleKey,
        onValueChange = { kaggleKey = it; configStore.kaggleKey = it },
        label = { Text("Kaggle API Key") },
        visualTransformation = PasswordVisualTransformation(),
        modifier = Modifier.fillMaxWidth()
    )
}

@Composable
fun SyncQrSection() {
    val qrBitmap = remember {
        val payload = SyncQrPayload(
            url = "http://192.168.1.15:48321/sync",
            token = NetworkSyncManager.generateEphemeralToken(),
            expiresAt = System.currentTimeMillis() + 300_000L,
            deviceName = "Android-Device"
        )
        NetworkSyncManager.generateQrBitmap(payload, sizePx = 720)
    }

    Text("Sync via Network & QR", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    Text("QR Code berukuran besar (>= 240dp) dengan Ephemeral Security Token:")
    Spacer(modifier = Modifier.height(12.dp))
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

@Composable
fun AccessibilitySection(configStore: SecureConfigStore) {
    var autoTranslate by remember { mutableStateOf(configStore.autoTranslateUiEnabled) }
    var provider by remember { mutableStateOf(configStore.imageProvider) }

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
                configStore.autoTranslateUiEnabled = it
            }
        )
    }
    Spacer(modifier = Modifier.height(16.dp))
    Text("Image Search Provider (Default: Pinterest)", fontWeight = FontWeight.Medium)
    Spacer(modifier = Modifier.height(6.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = { provider = "pinterest"; configStore.imageProvider = "pinterest" }) {
            Text(if (provider == "pinterest") "Pinterest ✓" else "Pinterest")
        }
        Button(onClick = { provider = "wikimedia"; configStore.imageProvider = "wikimedia" }) {
            Text(if (provider == "wikimedia") "Wikimedia ✓" else "Wikimedia")
        }
    }
}

@Composable
fun AiPackSection() {
    var password by remember { mutableStateOf("") }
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
        Button(onClick = { /* Trigger SAF CreateDocument + AiPackManager */ }) {
            Text("Export .AIPack")
        }
        Button(onClick = { /* Trigger SAF OpenDocument + AiPackManager */ }) {
            Text("Import .AIPack")
        }
    }
}

@Composable
fun NotificationsSection() {
    Text("Notifikasi & Pesan Dev", fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Spacer(modifier = Modifier.height(8.dp))
    Card(modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.padding(16.dp)) {
            Text("CHANGELOG • v2.0.0", fontSize = 11.sp, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
            Spacer(modifier = Modifier.height(4.dp))
            Text("Rilis Native Android & Recall Anti-Putus", fontWeight = FontWeight.SemiBold)
            Spacer(modifier = Modifier.height(4.dp))
            Text("Mendukung streaming token langsung dari Kaggle GPU, Network QR Sync, dan backup .AIPack terenkripsi AES-256.", fontSize = 13.sp)
        }
    }
}
