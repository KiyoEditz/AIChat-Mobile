package com.aichat.mobile.ui.screens

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.data.sync.NetworkSyncManager
import com.aichat.mobile.ui.MainViewModel
import com.aichat.mobile.ui.components.ChatBubble
import com.aichat.mobile.ui.components.RoundedSquareAvatar
import com.aichat.mobile.ui.theme.AiThemeTokens
import com.aichat.mobile.ui.theme.LocalAiTokens
import org.json.JSONObject

/**
 * Dedicated Settings Page matching AI Chat/public/settings.html + settings.css + docs/plan.
 */
@Composable
fun SettingsScreen(
    vm: MainViewModel,
    initialTab: Int = 0,
    onBack: () -> Unit,
    onThemeChanged: (mode: String, accentHex: String, bgHex: String) -> Unit
) {
    val t = LocalAiTokens.current
    var settingsTab by remember(initialTab) { mutableIntStateOf(initialTab) }
    val tabs = listOf("Configuration", "Sync (QR)", "Persona", "Appearance", "Accessibility", "Notifications", ".AIPack")

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(t.bgPrimary)
            .padding(horizontal = 14.dp, vertical = 14.dp)
    ) {
        // Settings Topbar (matches settings.css)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .border(1.dp, t.borderColor, RoundedCornerShape(8.dp))
                    .clickable { onBack() },
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = t.textSecondary)
            }
            Spacer(modifier = Modifier.width(12.dp))
            Text("Settings", fontSize = 19.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
        }
        Spacer(modifier = Modifier.height(14.dp))

        // Horizontal bordered nav card (matches @media max-width: 760px in settings.css)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(t.bgSecondary, RoundedCornerShape(12.dp))
                .border(1.dp, t.borderColor, RoundedCornerShape(12.dp))
                .horizontalScroll(rememberScrollState())
                .padding(5.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            tabs.forEachIndexed { idx, label ->
                val active = settingsTab == idx
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(if (active) t.accentGlow else Color.Transparent)
                        .clickable { settingsTab = idx }
                        .padding(horizontal = 12.dp, vertical = 8.dp)
                ) {
                    Text(
                        text = label,
                        fontSize = 13.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                        color = if (active) t.accentPrimary else t.textSecondary
                    )
                }
            }
        }
        Spacer(modifier = Modifier.height(14.dp))

        // Panel Card
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(t.bgSecondary, RoundedCornerShape(12.dp))
                .border(1.dp, t.borderColor, RoundedCornerShape(12.dp))
                .verticalScroll(rememberScrollState())
                .padding(18.dp)
        ) {
            when (settingsTab) {
                0 -> KaggleSettingsSection(vm)
                1 -> SyncQrSection(vm)
                2 -> PersonaSettingsSection(vm)
                3 -> AppearanceSection(vm, onThemeChanged)
                4 -> AccessibilitySection(vm)
                5 -> NotificationsSection(vm)
                6 -> AiPackSection(vm)
            }
        }
    }
}

@Composable
private fun KaggleSettingsSection(vm: MainViewModel) {
    val t = LocalAiTokens.current
    val store = vm.configStore
    val ctx = LocalContext.current

    var baseUrl by remember { mutableStateOf(store.baseUrl) }
    var apiKey by remember { mutableStateOf(store.apiKey) }
    var revealApi by remember { mutableStateOf(false) }
    var modelAlias by remember { mutableStateOf(store.modelAlias) }
    var kaggleUser by remember { mutableStateOf(store.kaggleUsername) }
    var kaggleKey by remember { mutableStateOf(store.kaggleKey) }
    var revealKaggle by remember { mutableStateOf(false) }
    var kernelSlug by remember { mutableStateOf(store.kaggleKernelSlug) }
    var datasetSlug by remember { mutableStateOf(store.kaggleDatasetSlug) }

    val kaggleJsonLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val raw = ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
            if (raw != null) {
                vm.importKaggleJson(raw)
                kaggleUser = store.kaggleUsername
                kaggleKey = store.kaggleKey
            }
        }
    }

    Text("1. DIRECT LLM CONNECTION", fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = t.accentPrimary)
    Text("Backend Connection", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(10.dp))

    OutlinedTextField(
        value = baseUrl,
        onValueChange = { baseUrl = it; store.baseUrl = it },
        label = { Text("Backend Base URL (trycloudflare.com)") },
        singleLine = true,
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = apiKey,
        onValueChange = { apiKey = it; store.apiKey = it },
        label = { Text("API Key") },
        visualTransformation = if (revealApi) VisualTransformation.None else PasswordVisualTransformation(),
        trailingIcon = {
            TextButton(onClick = { revealApi = !revealApi }) { Text(if (revealApi) "Hide" else "Reveal", fontSize = 11.sp) }
        },
        singleLine = true,
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = modelAlias,
        onValueChange = { modelAlias = it; store.modelAlias = it },
        label = { Text("Model Alias") },
        singleLine = true,
        modifier = Modifier.fillMaxWidth()
    )

    HorizontalDivider(modifier = Modifier.padding(vertical = 18.dp), color = t.borderColor)

    Text("2. KAGGLE REMOTE RUNNER (NO BROWSER)", fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = t.accentPrimary)
    Text("Kaggle Token & Auto-Tunnel", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(10.dp))

    OutlinedTextField(
        value = kaggleUser,
        onValueChange = { kaggleUser = it; store.kaggleUsername = it },
        label = { Text("Kaggle Username") },
        singleLine = true,
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    OutlinedTextField(
        value = kaggleKey,
        onValueChange = { kaggleKey = it; store.kaggleKey = it },
        label = { Text("Kaggle API Key") },
        visualTransformation = if (revealKaggle) VisualTransformation.None else PasswordVisualTransformation(),
        trailingIcon = {
            TextButton(onClick = { revealKaggle = !revealKaggle }) { Text(if (revealKaggle) "Hide" else "Reveal", fontSize = 11.sp) }
        },
        singleLine = true,
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedTextField(
            value = kernelSlug,
            onValueChange = { kernelSlug = it; store.kaggleKernelSlug = it },
            label = { Text("Kernel Slug") },
            singleLine = true,
            modifier = Modifier.weight(1f)
        )
        OutlinedTextField(
            value = datasetSlug,
            onValueChange = { datasetSlug = it; store.kaggleDatasetSlug = it },
            label = { Text("Dataset Slug") },
            singleLine = true,
            modifier = Modifier.weight(1f)
        )
    }

    Spacer(modifier = Modifier.height(12.dp))
    Button(
        onClick = { vm.fetchKaggleTunnel() },
        colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
        modifier = Modifier.fillMaxWidth()
    ) { Text("Fetch Tunnel Otomatis dari Kaggle") }
    Spacer(modifier = Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
        OutlinedButton(onClick = { kaggleJsonLauncher.launch(arrayOf("application/json", "*/*")) }, modifier = Modifier.weight(1f)) {
            Text("Import kaggle.json", fontSize = 12.sp)
        }
        OutlinedButton(onClick = { vm.checkConnection() }, modifier = Modifier.weight(1f)) {
            Text("Test Connection", fontSize = 12.sp)
        }
    }
    Spacer(modifier = Modifier.height(6.dp))
    OutlinedButton(
        onClick = { vm.shutdownKaggleKernel() },
        modifier = Modifier.fillMaxWidth()
    ) { Text("Shutdown Kaggle Kernel", color = t.danger, fontSize = 12.sp) }
}

@Composable
private fun SyncQrSection(vm: MainViewModel) {
    val t = LocalAiTokens.current
    val payload by vm.syncQrPayload.collectAsState()
    var manualQrInput by remember { mutableStateOf("") }

    Text("LOCAL-FIRST NETWORK SYNC", fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = t.accentPrimary)
    Text("Sync PC ↔ Android (QR & Streaming)", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(10.dp))

    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(
            colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
            onClick = { vm.startSyncReceiver() }
        ) { Text("Buat QR Sync") }
        if (payload != null) {
            OutlinedButton(onClick = { vm.stopSyncReceiver() }) { Text("Tutup") }
        }
    }

    payload?.let { p ->
        val qrBitmap = remember(p) { NetworkSyncManager.generateQrBitmap(p, sizePx = 720) }
        Spacer(modifier = Modifier.height(12.dp))
        Text("Endpoint: ${p.url}", fontSize = 12.sp, color = t.textSecondary)
        Spacer(modifier = Modifier.height(8.dp))
        Column(
            modifier = Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(10.dp)).padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Image(bitmap = qrBitmap.asImageBitmap(), contentDescription = "Sync QR Code", modifier = Modifier.size(250.dp))
        }
    }

    HorizontalDivider(modifier = Modifier.padding(vertical = 16.dp), color = t.borderColor)
    Text("Mode Pengirim (Tempel Payload QR JSON):", fontWeight = FontWeight.SemiBold, color = t.textPrimary)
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
        colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
        onClick = { vm.sendSyncToQrJson(manualQrInput) },
        modifier = Modifier.fillMaxWidth()
    ) { Text("Kirim Data (Cek Diff SHA-256)") }
}

@Composable
private fun PersonaSettingsSection(vm: MainViewModel) {
    val t = LocalAiTokens.current
    val personas by vm.personas.collectAsState()
    var selectedId by remember { mutableStateOf<String?>(null) }
    val activeP = personas.firstOrNull { it.id == selectedId } ?: personas.firstOrNull()

    var name by remember(activeP?.id) { mutableStateOf(activeP?.name ?: "User") }
    var age by remember(activeP?.id) { mutableStateOf(activeP?.age?.toString() ?: "") }
    var gender by remember(activeP?.id) { mutableStateOf(activeP?.gender ?: "Male") }
    var height by remember(activeP?.id) { mutableStateOf(activeP?.height?.toString() ?: "") }
    var weight by remember(activeP?.id) { mutableStateOf(activeP?.weight?.toString() ?: "") }
    var extraKey by remember { mutableStateOf("Pekerjaan") }
    var extraVal by remember { mutableStateOf("") }
    val extras = remember(activeP?.id) {
        mutableStateMapOf<String, String>().apply {
            runCatching {
                val o = JSONObject(activeP?.extraAttributesJson ?: "{}")
                o.keys().forEach { k -> put(k, o.optString(k)) }
            }
        }
    }

    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(modifier = Modifier.weight(1f)) {
            Text("User Personas", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
            Text("Identitas untuk makro {{user}}.", fontSize = 12.5.sp, color = t.textSecondary)
        }
        OutlinedButton(onClick = {
            vm.savePersona(null, "New Persona", "Male", null, null, null, "{}")
        }) { Text("+ New Persona", fontSize = 12.sp) }
    }
    Spacer(modifier = Modifier.height(12.dp))

    Row(
        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        personas.forEach { p ->
            val sel = p.id == activeP?.id
            Column(
                modifier = Modifier
                    .width(130.dp)
                    .background(if (sel) t.accentGlow else t.bgTertiary, RoundedCornerShape(8.dp))
                    .border(1.dp, if (sel) t.accentPrimary else t.borderColor, RoundedCornerShape(8.dp))
                    .clickable { selectedId = p.id }
                    .padding(10.dp)
            ) {
                Text(p.name, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = t.textPrimary, maxLines = 1)
                Text("${p.gender}${p.age?.let { " • $it" } ?: ""}", fontSize = 11.sp, color = t.textMuted)
            }
        }
    }
    Spacer(modifier = Modifier.height(14.dp))

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(t.bgPrimary, RoundedCornerShape(10.dp))
            .border(1.dp, t.borderColor, RoundedCornerShape(10.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            RoundedSquareAvatar(avatarPath = null, fallbackLabel = name, size = 52.dp, radius = 8.dp, active = true)
            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                label = { Text("Name") },
                singleLine = true,
                modifier = Modifier.weight(1f)
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(value = age, onValueChange = { age = it }, label = { Text("Age") }, singleLine = true, modifier = Modifier.weight(1f))
            OutlinedTextField(value = gender, onValueChange = { gender = it }, label = { Text("Gender") }, singleLine = true, modifier = Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(value = height, onValueChange = { height = it }, label = { Text("Height (cm)") }, singleLine = true, modifier = Modifier.weight(1f))
            OutlinedTextField(value = weight, onValueChange = { weight = it }, label = { Text("Weight (kg)") }, singleLine = true, modifier = Modifier.weight(1f))
        }
        Text("Additional Attributes (Optional)", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
        extras.forEach { (k, v) ->
            Text("• $k: $v", fontSize = 12.sp, color = t.textSecondary)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(value = extraKey, onValueChange = { extraKey = it }, label = { Text("Key") }, singleLine = true, modifier = Modifier.weight(1f))
            OutlinedTextField(value = extraVal, onValueChange = { extraVal = it }, label = { Text("Value") }, singleLine = true, modifier = Modifier.weight(1f))
            OutlinedButton(onClick = {
                if (extraKey.isNotBlank() && extraVal.isNotBlank()) {
                    extras[extraKey.trim()] = extraVal.trim()
                    extraVal = ""
                }
            }) { Text("+") }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(
                colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
                onClick = {
                    val json = JSONObject().apply { extras.forEach { (k, v) -> put(k, v) } }.toString()
                    vm.savePersona(activeP?.id, name, gender, age.toIntOrNull(), height.toIntOrNull(), weight.toIntOrNull(), json)
                }
            ) { Text("Save Persona") }
            if (activeP != null && personas.size > 1) {
                OutlinedButton(onClick = { vm.deletePersona(activeP.id) }) {
                    Text("Delete", color = t.danger)
                }
            }
        }
    }
}

@Composable
private fun AppearanceSection(
    vm: MainViewModel,
    onThemeChanged: (mode: String, accentHex: String, bgHex: String) -> Unit
) {
    val t = LocalAiTokens.current
    val store = vm.configStore
    var mode by remember { mutableStateOf(store.themeMode) }
    var fontSizePreset by remember { mutableStateOf(store.fontSizePreset) }
    var accentHex by remember { mutableStateOf(store.accentHex) }
    var bgHex by remember { mutableStateOf(store.bgHex) }
    var selectedLang by remember { mutableStateOf(store.uiLanguageCode) }
    val langs = listOf("ID", "EN", "JP", "KO", "ZH", "AR", "DE", "ES", "FR", "HI", "PT", "RU")

    Text("Appearance & Theme", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Text("Calm, low-glare surfaces designed for long reading sessions.", fontSize = 12.5.sp, color = t.textSecondary)
    Spacer(modifier = Modifier.height(14.dp))

    Text("Theme:", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = t.textSecondary)
    Spacer(modifier = Modifier.height(6.dp))
    Row(
        modifier = Modifier
            .background(t.bgTertiary, RoundedCornerShape(8.dp))
            .border(1.dp, t.borderColor, RoundedCornerShape(8.dp))
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        listOf("system" to "System", "dark" to "Dark", "light" to "Light").forEach { (key, label) ->
            val sel = mode == key
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .background(if (sel) t.bgSecondary else Color.Transparent)
                    .clickable {
                        mode = key
                        if (key == "light") {
                            accentHex = AiThemeTokens.LIGHT_ACCENT_HEX
                            bgHex = AiThemeTokens.LIGHT_BG_HEX
                        } else if (key == "dark") {
                            accentHex = AiThemeTokens.DARK_ACCENT_HEX
                            bgHex = AiThemeTokens.DARK_BG_HEX
                        }
                        store.themeMode = key
                        store.accentHex = accentHex
                        store.bgHex = bgHex
                        onThemeChanged(mode, accentHex, bgHex)
                    }
                    .padding(horizontal = 14.dp, vertical = 6.dp)
            ) {
                Text(label, fontSize = 12.5.sp, fontWeight = if (sel) FontWeight.SemiBold else FontWeight.Medium, color = if (sel) t.textPrimary else t.textSecondary)
            }
        }
    }

    Spacer(modifier = Modifier.height(14.dp))
    Text("Font size:", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = t.textSecondary)
    Spacer(modifier = Modifier.height(6.dp))
    Row(
        modifier = Modifier
            .background(t.bgTertiary, RoundedCornerShape(8.dp))
            .border(1.dp, t.borderColor, RoundedCornerShape(8.dp))
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        listOf("small" to "Small", "medium" to "Medium", "large" to "Large").forEach { (key, label) ->
            val sel = fontSizePreset == key
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .background(if (sel) t.bgSecondary else Color.Transparent)
                    .clickable {
                        fontSizePreset = key
                        store.fontSizePreset = key
                    }
                    .padding(horizontal = 14.dp, vertical = 6.dp)
            ) {
                Text(label, fontSize = 12.5.sp, fontWeight = if (sel) FontWeight.SemiBold else FontWeight.Medium, color = if (sel) t.textPrimary else t.textSecondary)
            }
        }
    }

    Spacer(modifier = Modifier.height(14.dp))
    Text("Curated palettes:", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = t.textSecondary)
    Spacer(modifier = Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        AiThemeTokens.CURATED_PALETTES.forEach { pal ->
            val accCol = AiThemeTokens.parseHex(pal.accentHex, t.accentPrimary)
            val bgCol = AiThemeTokens.parseHex(pal.bgHex, t.bgPrimary)
            Box(
                modifier = Modifier
                    .size(32.dp)
                    .clip(CircleShape)
                    .background(Brush.linearGradient(listOf(accCol, accCol, bgCol, bgCol)))
                    .border(1.5.dp, t.borderColor, CircleShape)
                    .clickable {
                        mode = if (pal.isLight) "light" else "dark"
                        accentHex = pal.accentHex
                        bgHex = pal.bgHex
                        store.themeMode = mode
                        store.accentHex = accentHex
                        store.bgHex = bgHex
                        onThemeChanged(mode, accentHex, bgHex)
                    }
            )
        }
    }

    Spacer(modifier = Modifier.height(14.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedTextField(
            value = accentHex,
            onValueChange = { accentHex = it },
            label = { Text("Primary accent") },
            singleLine = true,
            modifier = Modifier.weight(1f)
        )
        OutlinedTextField(
            value = bgHex,
            onValueChange = { bgHex = it },
            label = { Text("Base surface") },
            singleLine = true,
            modifier = Modifier.weight(1f)
        )
    }
    Spacer(modifier = Modifier.height(10.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(
            colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
            onClick = {
                store.themeMode = mode
                store.accentHex = accentHex
                store.bgHex = bgHex
                onThemeChanged(mode, accentHex, bgHex)
            }
        ) { Text("Apply & Save") }
        OutlinedButton(onClick = {
            mode = "system"
            fontSizePreset = "medium"
            accentHex = AiThemeTokens.DARK_ACCENT_HEX
            bgHex = AiThemeTokens.DARK_BG_HEX
            store.themeMode = mode
            store.fontSizePreset = fontSizePreset
            store.accentHex = accentHex
            store.bgHex = bgHex
            onThemeChanged(mode, accentHex, bgHex)
        }) { Text("Reset") }
    }

    Spacer(modifier = Modifier.height(16.dp))
    Text("Live preview", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = t.textSecondary)
    Spacer(modifier = Modifier.height(6.dp))
    val previewFontSp = when (fontSizePreset) {
        "small" -> 14
        "large" -> 18
        else -> 16
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(t.bgPrimary, RoundedCornerShape(10.dp))
            .border(1.dp, t.borderColor, RoundedCornerShape(10.dp))
            .padding(8.dp)
    ) {
        ChatBubble(
            text = "*The rain outside has settled into a quiet mist.* \"Tell me what you would like to explore next.\"",
            isUser = false,
            fontSizeSp = previewFontSp,
            showActions = false
        )
        ChatBubble(
            text = "Let's review the notes from our last chapter.",
            isUser = true,
            fontSizeSp = previewFontSp,
            avatarFallback = "U",
            showActions = false
        )
    }

    Spacer(modifier = Modifier.height(16.dp))
    Text("UI Language (12 Languages):", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(6.dp))
    Row(modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        langs.forEach { code ->
            FilterChip(
                selected = selectedLang == code,
                onClick = {
                    selectedLang = code
                    store.uiLanguageCode = code
                    vm.localizer.loadLanguage(code)
                },
                label = { Text(code, fontSize = 11.sp) }
            )
        }
    }
}

@Composable
private fun AccessibilitySection(vm: MainViewModel) {
    val t = LocalAiTokens.current
    val store = vm.configStore
    var autoTranslate by remember { mutableStateOf(store.autoTranslateUiEnabled) }
    var provider by remember { mutableStateOf(store.imageProvider) }

    Text("Accessibility", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(12.dp))
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text("Auto-Translate UI (Package)", fontWeight = FontWeight.Medium, color = t.textPrimary)
            Text("Menerjemahkan UI otomatis dari package bahasa yang ada", fontSize = 12.sp, color = t.textSecondary)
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
    Text("Image Search Provider (Default: Pinterest)", fontWeight = FontWeight.Medium, color = t.textPrimary)
    Spacer(modifier = Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        FilterChip(
            selected = provider == "pinterest",
            onClick = { provider = "pinterest"; store.imageProvider = "pinterest" },
            label = { Text("Pinterest (Default)") }
        )
        FilterChip(
            selected = provider == "wikimedia",
            onClick = { provider = "wikimedia"; store.imageProvider = "wikimedia" },
            label = { Text("Wikimedia Commons") }
        )
    }
}

@Composable
private fun AiPackSection(vm: MainViewModel) {
    val t = LocalAiTokens.current
    var password by remember { mutableStateOf("") }
    var reveal by remember { mutableStateOf(false) }

    val exportLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/octet-stream")
    ) { uri -> if (uri != null) vm.exportAiPackToUri(uri, password.ifBlank { null }) }

    val importLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri -> if (uri != null) vm.importAiPackFromUri(uri, password.ifBlank { null }) }

    Text("ENCRYPTED ARCHIVE (.AIPACK)", fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = t.accentPrimary)
    Text("Export / Import .AIPack", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(10.dp))
    OutlinedTextField(
        value = password,
        onValueChange = { password = it },
        label = { Text("Sandi Enkripsi AES-256 (Opsional — Selalu Aktif)") },
        visualTransformation = if (reveal) VisualTransformation.None else PasswordVisualTransformation(),
        trailingIcon = {
            TextButton(onClick = { reveal = !reveal }) { Text(if (reveal) "Hide" else "Reveal", fontSize = 11.sp) }
        },
        modifier = Modifier.fillMaxWidth()
    )
    Spacer(modifier = Modifier.height(12.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(
            colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
            onClick = { exportLauncher.launch("aichat_backup.aipack") }
        ) { Text("Export .AIPack") }
        OutlinedButton(onClick = { importLauncher.launch(arrayOf("*/*")) }) {
            Text("Import .AIPack")
        }
    }
}

@Composable
private fun NotificationsSection(vm: MainViewModel) {
    val t = LocalAiTokens.current
    val items by vm.notifications.collectAsState()
    Text("IN-APP RICH INBOX", fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = t.accentPrimary)
    Text("Notifications & Dev Messages", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
    Spacer(modifier = Modifier.height(10.dp))
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        items.forEach { n ->
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(t.bgPrimary, RoundedCornerShape(10.dp))
                    .border(1.dp, t.borderColor, RoundedCornerShape(10.dp))
                    .padding(14.dp)
            ) {
                Text("${n.type} • ${n.publishedAt}", fontSize = 11.sp, color = t.accentPrimary, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace)
                Spacer(modifier = Modifier.height(4.dp))
                Text(n.title, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
                Spacer(modifier = Modifier.height(4.dp))
                Text(n.body, fontSize = 13.sp, color = t.textSecondary)
            }
        }
    }
}
