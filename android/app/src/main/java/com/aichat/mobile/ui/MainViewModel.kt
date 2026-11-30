package com.aichat.mobile.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.aichat.mobile.data.ChatRepository
import com.aichat.mobile.data.local.*
import com.aichat.mobile.data.remote.*
import com.aichat.mobile.data.sync.NetworkSyncManager
import com.aichat.mobile.data.sync.SyncQrPayload
import com.aichat.mobile.service.GenerationForegroundService
import com.aichat.mobile.ui.i18n.UiLocalizer
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.json.JSONArray
import java.io.File
import java.util.UUID

class MainViewModel(application: Application) : AndroidViewModel(application) {
    val configStore = SecureConfigStore(application)
    val db = AppDatabase.getInstance(application)
    val kaggleClient = KaggleApiClient()
    val llamaClient = LlamaStreamingClient()
    val imageClient = ImageProviderClient()
    val notificationsClient = NotificationsClient()
    val localizer = UiLocalizer(application).apply { loadLanguage(configStore.uiLanguageCode) }
    val repository = ChatRepository(application, db, llamaClient, configStore)

    val characters: StateFlow<List<CharacterEntity>> = db.characterDao().observeAll()
        .stateIn(viewModelScope, SharingStarted.Lazily, emptyList())

    val personas: StateFlow<List<PersonaEntity>> = db.personaDao().observeAll()
        .stateIn(viewModelScope, SharingStarted.Lazily, emptyList())

    val groups: StateFlow<List<ChatGroupEntity>> = db.groupDao().observeAll()
        .stateIn(viewModelScope, SharingStarted.Lazily, emptyList())

    private val _activeSession = MutableStateFlow<ChatSessionEntity?>(null)
    val activeSession: StateFlow<ChatSessionEntity?> = _activeSession.asStateFlow()

    @OptIn(ExperimentalCoroutinesApi::class)
    val activeTargetSessions: StateFlow<List<ChatSessionEntity>> = _activeSession
        .map { it?.targetId }
        .distinctUntilChanged()
        .flatMapLatest { tid ->
            if (tid == null) flowOf(emptyList()) else db.chatDao().observeSessions(tid)
        }
        .stateIn(viewModelScope, SharingStarted.Lazily, emptyList())

    @OptIn(ExperimentalCoroutinesApi::class)
    val activeMessages: StateFlow<List<MessageEntity>> = _activeSession
        .flatMapLatest { session ->
            if (session == null) flowOf(emptyList()) else db.chatDao().observeMessages(session.id)
        }
        .stateIn(viewModelScope, SharingStarted.Lazily, emptyList())

    private val _activeMemory = MutableStateFlow<MemoryEntity?>(null)
    val activeMemory: StateFlow<MemoryEntity?> = _activeMemory.asStateFlow()

    private val _isGenerating = MutableStateFlow(false)
    val isGenerating: StateFlow<Boolean> = _isGenerating.asStateFlow()

    private val _isConnected = MutableStateFlow(false)
    val isConnected: StateFlow<Boolean> = _isConnected.asStateFlow()

    private val _statusMessage = MutableStateFlow<String?>(null)
    val statusMessage: StateFlow<String?> = _statusMessage.asStateFlow()

    private val _imageSearchResults = MutableStateFlow<List<String>>(emptyList())
    val imageSearchResults: StateFlow<List<String>> = _imageSearchResults.asStateFlow()

    private val _notifications = MutableStateFlow<List<DevNotification>>(emptyList())
    val notifications: StateFlow<List<DevNotification>> = _notifications.asStateFlow()

    private val _syncQrPayload = MutableStateFlow<SyncQrPayload?>(null)
    val syncQrPayload: StateFlow<SyncQrPayload?> = _syncQrPayload.asStateFlow()

    init {
        viewModelScope.launch {
            DefaultCharacterSeeder.seedIfEmpty(application, db)
            ensureDefaultPersona()
            autoRecallInterruptedMessages()
            loadNotifications()
            checkConnection()
        }
        viewModelScope.launch {
            while (isActive) {
                delay(60_000L)
                val url = configStore.baseUrl
                if (url.isNotBlank()) {
                    _isConnected.value = kaggleClient.sendHeartbeat(url, configStore.apiKey)
                }
            }
        }
    }

    private suspend fun ensureDefaultPersona() {
        if (db.personaDao().getAllActive().isEmpty()) {
            db.personaDao().upsert(
                PersonaEntity(
                    id = "default_persona",
                    name = "User",
                    gender = "Male",
                    age = 20
                )
            )
        }
    }

    fun checkConnection() {
        viewModelScope.launch {
            val url = configStore.baseUrl
            if (url.isBlank()) {
                _isConnected.value = false
                return@launch
            }
            val ok = kaggleClient.sendHeartbeat(url, configStore.apiKey)
            _isConnected.value = ok
            _statusMessage.value = if (ok) "Terhubung ke server LLM!" else "Server belum merespons."
        }
    }

    fun clearStatusMessage() {
        _statusMessage.value = null
    }

    fun loadNotifications() {
        viewModelScope.launch {
            _notifications.value = notificationsClient.fetchNotifications(
                "https://raw.githubusercontent.com/KiyoEditz/AIChat-Mobile/main/notifications.json"
            )
        }
    }

    fun startSyncReceiver() {
        _syncQrPayload.value = NetworkSyncManager.startReceiverServer(db, viewModelScope) { itemLabel ->
            _statusMessage.value = "Sync diterima: $itemLabel"
        }
    }

    fun stopSyncReceiver() {
        NetworkSyncManager.stopReceiverServer()
        _syncQrPayload.value = null
    }

    fun sendSyncToQrJson(rawQrJson: String) {
        val payload = SyncQrPayload.fromJson(rawQrJson)
        if (payload == null) {
            _statusMessage.value = "Format QR Sync tidak valid."
            return
        }
        viewModelScope.launch {
            val res = NetworkSyncManager.sendCharactersToPeer(db, payload)
            _statusMessage.value = res.fold(
                onSuccess = { count -> "Sync selesai! $count item baru/diperbarui dikirim." },
                onFailure = { "Sync gagal: ${it.message}" }
            )
        }
    }

    fun shutdownKaggleKernel() {
        viewModelScope.launch {
            val url = configStore.baseUrl
            if (url.isBlank()) {
                _statusMessage.value = "Tidak ada Tunnel URL aktif."
                return@launch
            }
            val ok = kaggleClient.sendShutdown(url, configStore.apiKey)
            if (ok) _isConnected.value = false
            _statusMessage.value = if (ok) "Sinyal shutdown dikirim ke Kaggle!" else "Gagal mengirim shutdown."
        }
    }

    fun importKaggleJson(rawJson: String) {
        val creds = kaggleClient.parseKaggleJson(rawJson)
        if (creds == null) {
            _statusMessage.value = "File kaggle.json tidak valid."
            return
        }
        configStore.kaggleUsername = creds.first
        configStore.kaggleKey = creds.second
        _statusMessage.value = "Kredensial Kaggle (${creds.first}) berhasil diimpor."
    }

    private fun setForegroundService(active: Boolean) {
        val ctx = getApplication<Application>()
        val intent = Intent(ctx, GenerationForegroundService::class.java)
        if (active) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ctx.startForegroundService(intent)
            } else {
                ctx.startService(intent)
            }
        } else {
            ctx.stopService(intent)
        }
    }

    private suspend fun autoRecallInterruptedMessages() {
        val interrupted = db.chatDao().getInterruptedWithRequestId()
        interrupted.forEach { msg -> repository.recallInterruptedMessage(msg) }
    }

    private suspend fun refreshActiveMemory(session: ChatSessionEntity) {
        _activeMemory.value = db.memoryDao().getMemory(session.type, session.targetId)
    }

    fun openOrStartPrivateChat(character: CharacterEntity, forceNew: Boolean = false, onOpened: () -> Unit = {}) {
        viewModelScope.launch {
            val existing = if (forceNew) null else db.chatDao().observeSessions(character.id).firstOrNull()?.firstOrNull()
            val session = existing ?: repository.createPrivateSession(character)
            _activeSession.value = session
            refreshActiveMemory(session)
            onOpened()
        }
    }

    fun openOrStartGroupChat(group: ChatGroupEntity, forceNew: Boolean = false, onOpened: () -> Unit = {}) {
        viewModelScope.launch {
            val existing = if (forceNew) null else db.chatDao().observeSessions(group.id).firstOrNull()?.firstOrNull()
            val session = existing ?: repository.createGroupSession(group)
            _activeSession.value = session
            refreshActiveMemory(session)
            onOpened()
        }
    }

    fun selectSession(session: ChatSessionEntity) {
        viewModelScope.launch {
            _activeSession.value = session
            refreshActiveMemory(session)
        }
    }

    fun deleteSession(sessionId: String) {
        viewModelScope.launch {
            db.chatDao().softDeleteSession(sessionId)
            if (_activeSession.value?.id == sessionId) {
                _activeSession.value = null
            }
        }
    }

    fun createNewChatForActive() {
        val sess = _activeSession.value ?: return
        viewModelScope.launch {
            if (sess.type == "private") {
                val c = db.characterDao().getById(sess.targetId) ?: return@launch
                openOrStartPrivateChat(c, forceNew = true)
            } else {
                val g = db.groupDao().getById(sess.targetId) ?: return@launch
                openOrStartGroupChat(g, forceNew = true)
            }
        }
    }

    fun sendUserMessage(text: String) {
        val session = _activeSession.value ?: return
        if (text.isBlank() || _isGenerating.value) return

        viewModelScope.launch {
            val existingMsgs = db.chatDao().getMessagesList(session.id)
            val now = System.currentTimeMillis()
            val trimmed = text.trim()

            // Auto-rename chat history on first user message
            if (existingMsgs.none { it.role == "user" }) {
                val newTitle = if (trimmed.length > 32) trimmed.take(32) + "…" else trimmed
                val renamed = session.copy(title = newTitle, updatedAt = now)
                db.chatDao().upsertSession(renamed)
                _activeSession.value = renamed
            }

            val userMsg = MessageEntity(
                id = UUID.randomUUID().toString(),
                sessionId = session.id,
                role = "user",
                alternatesJson = repository.encodeAlternates(listOf(trimmed)),
                activeAlternateIdx = 0,
                status = "DONE",
                createdAt = now,
                updatedAt = now
            )
            db.chatDao().upsertMessage(userMsg)

            if (configStore.baseUrl.isBlank()) {
                db.chatDao().upsertMessage(
                    MessageEntity(
                        id = UUID.randomUUID().toString(),
                        sessionId = session.id,
                        role = "assistant",
                        speakerId = session.targetId,
                        alternatesJson = repository.encodeAlternates(
                            listOf("*Belum terhubung ke server LLM.* Buka **Settings → Configuration** untuk mengisi URL Cloudflare Tunnel atau Kaggle Token.")
                        ),
                        activeAlternateIdx = 0,
                        status = "DONE",
                        createdAt = now + 1,
                        updatedAt = now + 1
                    )
                )
                return@launch
            }

            val responder = if (session.type == "group") {
                val group = db.groupDao().getById(session.targetId) ?: return@launch
                repository.resolveGroupResponder(group, trimmed) ?: return@launch
            } else {
                db.characterDao().getById(session.targetId) ?: return@launch
            }

            setForegroundService(true)
            try {
                repository.streamAssistantReply(
                    session = session,
                    respondingCharacter = responder,
                    sampler = SamplerConfig(),
                    onStatusUpdate = { _isGenerating.value = it }
                )
            } finally {
                setForegroundService(false)
            }
        }
    }

    fun triggerGroupManualTurn(character: CharacterEntity) {
        val session = _activeSession.value ?: return
        if (_isGenerating.value) return
        viewModelScope.launch {
            setForegroundService(true)
            try {
                repository.streamAssistantReply(
                    session = session,
                    respondingCharacter = character,
                    sampler = SamplerConfig(),
                    onStatusUpdate = { _isGenerating.value = it }
                )
            } finally {
                setForegroundService(false)
            }
        }
    }

    fun regenerateMessage(msg: MessageEntity) {
        val session = _activeSession.value ?: return
        if (_isGenerating.value) return
        viewModelScope.launch {
            val responder = db.characterDao().getById(msg.speakerId ?: session.targetId) ?: return@launch
            setForegroundService(true)
            try {
                repository.streamAssistantReply(
                    session = session,
                    respondingCharacter = responder,
                    sampler = SamplerConfig(),
                    existingAssistantMsg = msg,
                    onStatusUpdate = { _isGenerating.value = it }
                )
            } finally {
                setForegroundService(false)
            }
        }
    }

    fun switchAlternate(msg: MessageEntity, delta: Int) {
        viewModelScope.launch { repository.switchAlternate(msg, delta) }
    }

    fun editMessage(msg: MessageEntity, newText: String) {
        viewModelScope.launch { repository.editMessage(msg, newText) }
    }

    fun deleteMessage(msgId: String) {
        viewModelScope.launch { db.chatDao().deleteMessage(msgId) }
    }

    fun recallMessage(msg: MessageEntity) {
        viewModelScope.launch {
            val ok = repository.recallInterruptedMessage(msg)
            _statusMessage.value = if (ok) "Berhasil recall dari Kaggle!" else "Job tidak ditemukan atau kedaluwarsa."
        }
    }

    fun saveCharacter(
        id: String?,
        name: String,
        gender: String,
        age: String,
        avatarPath: String?,
        systemPrompt: String,
        personality: String,
        scenario: String,
        firstMessage: String,
        exampleDialogue: String
    ) {
        viewModelScope.launch {
            val entity = CharacterEntity(
                id = id ?: UUID.randomUUID().toString(),
                name = name.trim(),
                gender = gender,
                age = age,
                avatarPath = avatarPath,
                systemPrompt = systemPrompt,
                personality = personality,
                scenario = scenario,
                firstMessage = firstMessage,
                exampleDialogue = exampleDialogue,
                updatedAt = System.currentTimeMillis()
            )
            db.characterDao().upsert(entity)
            _statusMessage.value = "Karakter '$name' tersimpan."
        }
    }

    fun deleteCharacter(id: String) {
        viewModelScope.launch {
            db.characterDao().softDelete(id)
            if (_activeSession.value?.targetId == id) {
                _activeSession.value = null
            }
        }
    }

    fun savePersona(
        id: String?,
        name: String,
        gender: String,
        age: Int?,
        height: Int?,
        weight: Int?,
        extraAttributesJson: String = "{}"
    ) {
        viewModelScope.launch {
            db.personaDao().upsert(
                PersonaEntity(
                    id = id ?: UUID.randomUUID().toString(),
                    name = name.trim(),
                    gender = gender,
                    age = age,
                    height = height,
                    weight = weight,
                    extraAttributesJson = extraAttributesJson,
                    updatedAt = System.currentTimeMillis()
                )
            )
            _statusMessage.value = "Persona '$name' tersimpan."
        }
    }

    fun deletePersona(id: String) {
        viewModelScope.launch { db.personaDao().softDelete(id) }
    }

    fun saveGroup(name: String, scenario: String, memberIds: List<String>) {
        viewModelScope.launch {
            val arr = JSONArray().apply { memberIds.forEach { put(it) } }
            val entity = ChatGroupEntity(
                id = UUID.randomUUID().toString(),
                name = name.trim(),
                scenario = scenario,
                memberIdsJson = arr.toString(),
                updatedAt = System.currentTimeMillis()
            )
            db.groupDao().upsert(entity)
            openOrStartGroupChat(entity)
            _statusMessage.value = "Grup '$name' tersimpan."
        }
    }

    fun saveFullMemory(facts: List<String>, events: List<String>, summary: String, personaId: String?) {
        val session = _activeSession.value ?: return
        viewModelScope.launch {
            val factsArr = JSONArray().apply { facts.forEach { put(it) } }
            val eventsArr = JSONArray().apply { events.forEach { put(it) } }
            val entity = MemoryEntity(
                id = "${session.type}_${session.targetId}",
                scope = session.type,
                targetId = session.targetId,
                factsJson = factsArr.toString(),
                eventsJson = eventsArr.toString(),
                summary = summary,
                activePersonaId = personaId,
                updatedAt = System.currentTimeMillis()
            )
            db.memoryDao().upsert(entity)
            _activeMemory.value = entity
            _statusMessage.value = "Memory tersimpan."
        }
    }

    fun summarizeActiveMemory() {
        val session = _activeSession.value ?: return
        viewModelScope.launch {
            _statusMessage.value = "Meringkas memori dengan AI..."
            val res = repository.summarizeSessionMemory(session)
            res.onSuccess { updated ->
                _activeMemory.value = updated
                _statusMessage.value = "Memori berhasil diringkas!"
            }.onFailure {
                _statusMessage.value = "Gagal meringkas: ${it.message}"
            }
        }
    }

    fun fetchKaggleTunnel() {
        viewModelScope.launch {
            val user = configStore.kaggleUsername
            val key = configStore.kaggleKey
            if (user.isBlank() || key.isBlank()) {
                _statusMessage.value = "Isi Kaggle Username & Key terlebih dahulu."
                return@launch
            }
            _statusMessage.value = "Mengambil tunnel_state.json dari Kaggle..."
            val res = kaggleClient.fetchTunnelState(user, key, configStore.kaggleDatasetSlug)
            res.onSuccess { state ->
                configStore.baseUrl = state.tunnelUrl
                configStore.apiKey = state.apiKey
                _isConnected.value = true
                _statusMessage.value = "Terhubung ke Tunnel: ${state.tunnelUrl}"
            }.onFailure {
                _statusMessage.value = "Gagal ambil tunnel: ${it.message}"
            }
        }
    }

    fun searchAvatarImages(query: String) {
        viewModelScope.launch {
            val res = imageClient.searchImages(query, configStore.imageProvider)
            _imageSearchResults.value = res.getOrDefault(emptyList())
        }
    }

    fun exportAiPackToUri(uri: Uri, password: String?) {
        viewModelScope.launch {
            val ctx = getApplication<Application>()
            val tempFile = File(ctx.cacheDir, "export_temp.aipack")
            val res = repository.exportAiPack(tempFile, password)
            res.onSuccess { file ->
                ctx.contentResolver.openOutputStream(uri)?.use { out ->
                    file.inputStream().use { it.copyTo(out) }
                }
                file.delete()
                _statusMessage.value = "Export .AIPack berhasil!"
            }.onFailure {
                _statusMessage.value = "Export gagal: ${it.message}"
            }
        }
    }

    fun importAiPackFromUri(uri: Uri, password: String?) {
        viewModelScope.launch {
            val ctx = getApplication<Application>()
            val tempFile = File(ctx.cacheDir, "import_temp.aipack")
            ctx.contentResolver.openInputStream(uri)?.use { input ->
                tempFile.outputStream().use { input.copyTo(it) }
            }
            val res = repository.importAiPack(tempFile, password)
            tempFile.delete()
            _statusMessage.value = res.fold(
                onSuccess = { count -> "Import berhasil ($count karakter dipulihkan)." },
                onFailure = { "Import gagal: ${it.message}" }
            )
        }
    }
}
