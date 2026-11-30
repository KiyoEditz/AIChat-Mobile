package com.aichat.mobile.ui.screens

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.aichat.mobile.ui.MainViewModel
import com.aichat.mobile.ui.components.RoundedSquareAvatar
import com.aichat.mobile.ui.theme.AiChatTheme
import com.aichat.mobile.ui.theme.LocalAiTokens
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            val vm: MainViewModel = viewModel()
            var themeMode by remember { mutableStateOf(vm.configStore.themeMode) }
            var accentHex by remember { mutableStateOf(vm.configStore.accentHex) }
            var bgHex by remember { mutableStateOf(vm.configStore.bgHex) }

            AiChatTheme(themeMode = themeMode, accentHex = accentHex, bgHex = bgHex) {
                MainShell(
                    vm = vm,
                    onThemeChanged = { m, acc, bg ->
                        themeMode = m
                        accentHex = acc
                        bgHex = bg
                    }
                )
            }
        }
    }
}

@Composable
fun MainShell(
    vm: MainViewModel,
    onThemeChanged: (String, String, String) -> Unit
) {
    val t = LocalAiTokens.current
    val scope = rememberCoroutineScope()
    val drawerState = rememberDrawerState(initialValue = DrawerValue.Closed)
    val snackbarHostState = remember { SnackbarHostState() }

    val statusMsg by vm.statusMessage.collectAsState()
    val characters by vm.characters.collectAsState()
    val groups by vm.groups.collectAsState()
    val activeSession by vm.activeSession.collectAsState()
    val targetSessions by vm.activeTargetSessions.collectAsState()
    val isConnected by vm.isConnected.collectAsState()

    var activePage by remember { mutableStateOf("main") } // "main" | "settings" | "donate"
    var settingsInitialTab by remember { mutableIntStateOf(0) }
    var sidebarTab by remember { mutableIntStateOf(0) } // 0 = Characters, 1 = Group Chats
    var searchQuery by remember { mutableStateOf("") }
    var showNewCharDialog by remember { mutableStateOf(false) }
    var showNewGroupDialog by remember { mutableStateOf(false) }

    LaunchedEffect(statusMsg) {
        statusMsg?.let {
            snackbarHostState.showSnackbar(it)
            vm.clearStatusMessage()
        }
    }

    if (activePage == "settings") {
        Scaffold(snackbarHost = { SnackbarHost(snackbarHostState) }, containerColor = t.bgPrimary) { pad ->
            Box(modifier = Modifier.fillMaxSize().padding(pad)) {
                SettingsScreen(
                    vm = vm,
                    initialTab = settingsInitialTab,
                    onBack = { activePage = "main" },
                    onThemeChanged = onThemeChanged
                )
            }
        }
        return
    }

    if (activePage == "donate") {
        Scaffold(snackbarHost = { SnackbarHost(snackbarHostState) }, containerColor = t.bgPrimary) { pad ->
            Box(modifier = Modifier.fillMaxSize().padding(pad)) {
                DonateScreen(
                    onBack = { activePage = "main" },
                    onCopied = { msg -> scope.launch { snackbarHostState.showSnackbar(msg) } }
                )
            }
        }
        return
    }

    // Exact mobile drawer layout matching AI Chat/public/index.html (.sidebar + .main-area)
    ModalNavigationDrawer(
        drawerState = drawerState,
        drawerContent = {
            ModalDrawerSheet(
                drawerContainerColor = t.bgSecondary,
                modifier = Modifier.width(292.dp)
            ) {
                Column(modifier = Modifier.fillMaxSize()) {
                    // Sidebar Header (56dp): ✦ AI Chat + Donate ♥ + Settings ⚙
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(56.dp)
                            .border(0.5.dp, t.borderColor)
                            .padding(horizontal = 14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("✦", fontSize = 20.sp, color = t.accentPrimary)
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("AI Chat", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = t.textPrimary, modifier = Modifier.weight(1f))
                        IconButton(onClick = {
                            scope.launch { drawerState.close() }
                            activePage = "donate"
                        }, modifier = Modifier.size(34.dp)) {
                            Icon(Icons.Default.FavoriteBorder, contentDescription = "Support", tint = t.textSecondary, modifier = Modifier.size(18.dp))
                        }
                        IconButton(onClick = {
                            scope.launch { drawerState.close() }
                            settingsInitialTab = 0
                            activePage = "settings"
                        }, modifier = Modifier.size(34.dp)) {
                            Icon(Icons.Default.Settings, contentDescription = "Settings", tint = t.textSecondary, modifier = Modifier.size(18.dp))
                        }
                    }

                    // Sidebar Tabs: Characters | Group Chats
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        listOf(0 to "Characters", 1 to "Group Chats").forEach { (idx, label) ->
                            val active = sidebarTab == idx
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(6.dp))
                                    .background(if (active) t.bgTertiary else Color.Transparent)
                                    .border(1.dp, if (active) t.borderColor else Color.Transparent, RoundedCornerShape(6.dp))
                                    .clickable { sidebarTab = idx }
                                    .padding(vertical = 7.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    label,
                                    fontSize = 12.sp,
                                    fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                                    color = if (active) t.textPrimary else t.textSecondary
                                )
                            }
                        }
                    }

                    // + New Character / + New Group button
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 4.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .background(t.bgTertiary)
                            .border(1.dp, t.borderColor, RoundedCornerShape(6.dp))
                            .clickable {
                                if (sidebarTab == 0) showNewCharDialog = true else showNewGroupDialog = true
                            }
                            .padding(vertical = 8.dp),
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Add, contentDescription = null, tint = t.accentPrimary, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(if (sidebarTab == 0) "New Character" else "New Group", fontSize = 13.sp, color = t.textPrimary)
                    }

                    // Search bar
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text(if (sidebarTab == 0) "Search characters…" else "Search groups…", fontSize = 12.5.sp) },
                        singleLine = true,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                    )

                    // Character / Group List
                    LazyColumn(
                        modifier = Modifier.weight(3f).padding(horizontal = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp)
                    ) {
                        if (sidebarTab == 0) {
                            val filtered = characters.filter { it.name.contains(searchQuery, ignoreCase = true) }
                            items(filtered, key = { it.id }) { char ->
                                val isSel = activeSession?.targetId == char.id && activeSession?.type == "private"
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(if (isSel) t.bgTertiary else Color.Transparent)
                                        .border(1.dp, if (isSel) t.borderColor else Color.Transparent, RoundedCornerShape(8.dp))
                                        .clickable {
                                            vm.openOrStartPrivateChat(char)
                                            scope.launch { drawerState.close() }
                                        }
                                        .padding(horizontal = 8.dp, vertical = 7.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    if (isSel) {
                                        Box(
                                            modifier = Modifier
                                                .width(2.5.dp)
                                                .height(26.dp)
                                                .background(t.accentPrimary, RoundedCornerShape(2.dp))
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                    }
                                    RoundedSquareAvatar(char.avatarPath, char.name, size = 34.dp, radius = 6.dp, active = isSel)
                                    Spacer(modifier = Modifier.width(10.dp))
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(char.name, fontSize = 13.sp, fontWeight = if (isSel) FontWeight.SemiBold else FontWeight.Medium, color = t.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(char.personality, fontSize = 11.5.sp, color = t.textMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }
                        } else {
                            val filtered = groups.filter { it.name.contains(searchQuery, ignoreCase = true) }
                            items(filtered, key = { it.id }) { grp ->
                                val isSel = activeSession?.targetId == grp.id && activeSession?.type == "group"
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(if (isSel) t.bgTertiary else Color.Transparent)
                                        .border(1.dp, if (isSel) t.borderColor else Color.Transparent, RoundedCornerShape(8.dp))
                                        .clickable {
                                            vm.openOrStartGroupChat(grp)
                                            scope.launch { drawerState.close() }
                                        }
                                        .padding(horizontal = 8.dp, vertical = 7.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    RoundedSquareAvatar(null, grp.name, size = 34.dp, radius = 6.dp, active = isSel)
                                    Spacer(modifier = Modifier.width(10.dp))
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(grp.name, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary, maxLines = 1)
                                        Text(grp.scenario.ifBlank { "Group chat" }, fontSize = 11.5.sp, color = t.textMuted, maxLines = 1)
                                    }
                                }
                            }
                        }
                    }

                    // Chat History section
                    if (targetSessions.isNotEmpty()) {
                        HorizontalDivider(color = t.borderColor)
                        Text(
                            "Chat History",
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = t.textMuted,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp)
                        )
                        LazyColumn(
                            modifier = Modifier.weight(2f).padding(horizontal = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            items(targetSessions, key = { it.id }) { sess ->
                                val isCurr = activeSession?.id == sess.id
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(if (isCurr) t.bgTertiary else Color.Transparent)
                                        .clickable {
                                            vm.selectSession(sess)
                                            scope.launch { drawerState.close() }
                                        }
                                        .padding(horizontal = 8.dp, vertical = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(Icons.Default.ChatBubbleOutline, contentDescription = null, tint = if (isCurr) t.accentPrimary else t.textMuted, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text(sess.title, fontSize = 12.5.sp, color = if (isCurr) t.textPrimary else t.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                    Icon(
                                        Icons.Default.DeleteOutline,
                                        contentDescription = "Delete",
                                        tint = t.textMuted,
                                        modifier = Modifier.size(16.dp).clickable { vm.deleteSession(sess.id) }
                                    )
                                }
                            }
                        }
                    }

                    // Sidebar Footer (Connection Status)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .border(0.5.dp, t.borderColor)
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(if (isConnected) t.success else t.textMuted)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(if (isConnected) "Connected" else "Disconnected", fontSize = 12.5.sp, color = t.textSecondary)
                    }
                }
            }
        }
    ) {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbarHostState) },
            containerColor = t.bgPrimary
        ) { padding ->
            Box(modifier = Modifier.fillMaxSize().padding(padding)) {
                if (activeSession == null) {
                    WelcomeScreen(
                        onOpenDrawer = { scope.launch { drawerState.open() } },
                        onOpenSettings = {
                            settingsInitialTab = 0
                            activePage = "settings"
                        },
                        onOpenDonate = { activePage = "donate" }
                    )
                } else {
                    ChatScreen(
                        vm = vm,
                        onOpenDrawer = { scope.launch { drawerState.open() } },
                        onManagePersonas = {
                            settingsInitialTab = 2
                            activePage = "settings"
                        }
                    )
                }
            }
        }
    }

    if (showNewCharDialog) {
        CharacterEditorModal(vm = vm, existing = null, onDismiss = { showNewCharDialog = false })
    }
    if (showNewGroupDialog) {
        GroupEditorModal(
            characters = characters,
            onSave = { n, s, m ->
                vm.saveGroup(n, s, m)
                showNewGroupDialog = false
                scope.launch { drawerState.close() }
            },
            onDismiss = { showNewGroupDialog = false }
        )
    }
}

/**
 * Exact port of #view-welcome from AI Chat/public/index.html.
 */
@Composable
fun WelcomeScreen(
    onOpenDrawer: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenDonate: () -> Unit
) {
    val t = LocalAiTokens.current
    Box(modifier = Modifier.fillMaxSize().background(t.bgPrimary)) {
        IconButton(
            onClick = onOpenDrawer,
            modifier = Modifier.align(Alignment.TopStart).padding(10.dp)
        ) {
            Icon(Icons.Default.Menu, contentDescription = "Toggle sidebar", tint = t.textSecondary)
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 64.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Text("✦", fontSize = 40.sp, color = t.accentPrimary)
            Spacer(modifier = Modifier.height(10.dp))
            Text("AI Character Chat", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                "Create custom AI characters and chat with them — powered by your own LLM",
                fontSize = 13.5.sp,
                color = t.textSecondary,
                textAlign = TextAlign.Center
            )
            Spacer(modifier = Modifier.height(22.dp))

            WelcomeStepCard("1", "Start your LLM backend", "Run your Kaggle notebook (or auto-start via Kaggle Token) and wait until llama-server is ready.")
            Spacer(modifier = Modifier.height(10.dp))
            WelcomeStepCard("2", "Connect your backend URL", "Paste your Cloudflare tunnel URL and API key into Settings.")
            Spacer(modifier = Modifier.height(10.dp))
            WelcomeStepCard("3", "Create a character & start chatting", "Define personality, scenario, and opening dialogue to begin.")

            Spacer(modifier = Modifier.height(24.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Button(
                    onClick = onOpenSettings,
                    colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent),
                    shape = RoundedCornerShape(8.dp),
                    modifier = Modifier.weight(1f).height(42.dp)
                ) { Text("Open Settings", fontSize = 13.sp, fontWeight = FontWeight.SemiBold) }

                OutlinedButton(
                    onClick = onOpenDonate,
                    shape = RoundedCornerShape(8.dp),
                    modifier = Modifier.weight(1f).height(42.dp)
                ) { Text("Support Project", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = t.textSecondary) }
            }
        }
    }
}

@Composable
private fun WelcomeStepCard(num: String, title: String, desc: String) {
    val t = LocalAiTokens.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(t.bgSecondary, RoundedCornerShape(10.dp))
            .border(1.dp, t.borderColor, RoundedCornerShape(10.dp))
            .padding(14.dp),
        verticalAlignment = Alignment.Top
    ) {
        Box(
            modifier = Modifier.size(28.dp).clip(CircleShape).background(t.accentPrimary),
            contentAlignment = Alignment.Center
        ) {
            Text(num, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = t.textOnAccent)
        }
        Spacer(modifier = Modifier.width(12.dp))
        Column {
            Text(title, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = t.textPrimary)
            Spacer(modifier = Modifier.height(2.dp))
            Text(desc, fontSize = 12.sp, lineHeight = 17.sp, color = t.textSecondary)
        }
    }
}
