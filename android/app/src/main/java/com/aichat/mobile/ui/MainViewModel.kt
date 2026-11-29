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
    val activeMessages: StateFlow<List<MessageEntity>> = _activeSession
        .flatMapLatest { session ->
            if (session == null) flowOf(emptyList()) else db.chatDao().observeMessages(session.id)
        }
        .stateIn(viewModelScope, SharingStarted.Lazily, emptyList())

    private val _isGenerating = MutableStateFlow(false)
    val isGenerating: StateFlow<Boolean> = _isGenerating.asStateFlow()

    private val _samplerConfig = MutableStateFlow(SamplerConfig())
    val samplerConfig: StateFlow<SamplerConfig> = _samplerConfig.asStateFlow()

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
            autoRecallInterruptedMessages()
            loadNotifications()
        }
        // Automatic 60-second heartbeat to keep Kaggle GPU alive while app is open
        viewModelScope.launch {
            while (isActive) {
                delay(60_000L)
                val url = configStore.baseUrl
                if (url.isNotBlank()) {
                    kaggleClient.sendHeartbeat(url, configStore.apiKey)
                }
            }
        }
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

    fun clearStatusMessage() {
        _statusMessage.value = null
    }

    fun updateSampler(newConfig: SamplerConfig) {
        _samplerConfig.value = newConfig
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
        interrupted.forEach { msg ->
            repository.recallInterruptedMessage(msg)
        }
    }

    fun openOrStartPrivateChat(character: CharacterEntity, onOpened: () -> Unit) {
        viewModelScope.launch {
            val existing = db.chatDao().observeSessions(character.id).firstOrNull()?.firstOrNull()
            val session = existing ?: repository.createPrivateSession(character)
            _activeSession.value = session
            onOpened()
        }
    }

    fun openOrStartGroupChat(group: ChatGroupEntity, onOpened: () -> Unit) {
        viewModelScope.launch {
            val existing = db.chatDao().observeSessions(group.id).firstOrNull()?.firstOrNull()
            val session = existing ?: repository.createGroupSession(group)
            _activeSession.value = session
            onOpened()
        }
    }

    fun sendUserMessage(text: String) {
        val session = _activeSession.value ?: return
        if (text.isBlank() || _isGenerating.value) return

        viewModelScope.launch {
            val now = System.currentTimeMillis()
            val userMsg = MessageEntity(
                id = UUID.randomUUID().toString(),
                sessionId = session.id,
                role = "user",
                alternatesJson = repository.encodeAlternates(listOf(text.trim())),
                activeAlternateIdx = 0,
                status = "DONE",
                createdAt = now,
                updatedAt = now
            )
            db.chatDao().upsertMessage(userMsg)

            val responder = if (session.type == "group") {
                val group = db.groupDao().getById(session.targetId) ?: return@launch
                repository.resolveGroupResponder(group, text) ?: return@launch
            } else {
                db.characterDao().getById(session.targetId) ?: return@launch
            }

            setForegroundService(true)
            try {
                repository.streamAssistantReply(
                    session = session,
                    respondingCharacter = responder,
                    sampler = _samplerConfig.value,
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
                    sampler = _samplerConfig.value,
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
                    sampler = _samplerConfig.value,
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
        avatarPath: String?,
        systemPrompt: String,
        personality: String,
        firstMessage: String
    ) {
        viewModelScope.launch {
            db.characterDao().upsert(
                CharacterEntity(
                    id = id ?: UUID.randomUUID().toString(),
                    name = name.trim(),
                    avatarPath = avatarPath,
                    systemPrompt = systemPrompt,
                    personality = personality,
                    firstMessage = firstMessage,
                    updatedAt = System.currentTimeMillis()
                )
            )
            _statusMessage.value = "Karakter '$name' tersimpan."
        }
    }

    fun deleteCharacter(id: String) {
        viewModelScope.launch { db.characterDao().softDelete(id) }
    }

    fun savePersona(name: String, gender: String, age: Int?) {
        viewModelScope.launch {
            db.personaDao().upsert(
                PersonaEntity(
                    id = UUID.randomUUID().toString(),
                    name = name.trim(),
                    gender = gender,
                    age = age,
                    updatedAt = System.currentTimeMillis()
                )
            )
            _statusMessage.value = "Persona '$name' tersimpan."
        }
    }

    fun saveGroup(name: String, scenario: String, memberIds: List<String>) {
        viewModelScope.launch {
            val arr = JSONArray().apply { memberIds.forEach { put(it) } }
            db.groupDao().upsert(
                ChatGroupEntity(
                    id = UUID.randomUUID().toString(),
                    name = name.trim(),
                    scenario = scenario,
                    memberIdsJson = arr.toString(),
                    updatedAt = System.currentTimeMillis()
                )
            )
            _statusMessage.value = "Grup '$name' tersimpan."
        }
    }

    fun summarizeActiveMemory() {
        val session = _activeSession.value ?: return
        viewModelScope.launch {
            _statusMessage.value = "Meringkas memori dengan AI..."
            val res = repository.summarizeSessionMemory(session)
            _statusMessage.value = res.fold(
                onSuccess = { "Memori berhasil diringkas!" },
                onFailure = { "Gagal meringkas: ${it.message}" }
            )
        }
    }

    fun setActivePersonaForSession(personaId: String) {
        val session = _activeSession.value ?: return
        viewModelScope.launch {
            val existing = db.memoryDao().getMemory(session.type, session.targetId)
            val updated = (existing ?: MemoryEntity(
                id = "${session.type}_${session.targetId}",
                scope = session.type,
                targetId = session.targetId
            )).copy(activePersonaId = personaId, updatedAt = System.currentTimeMillis())
            db.memoryDao().upsert(updated)
            _statusMessage.value = "Persona aktif diperbarui."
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
            val res = kaggleClient.fetchTunnelState(user, key)
            res.onSuccess { state ->
                configStore.baseUrl = state.tunnelUrl
                configStore.apiKey = state.apiKey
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
