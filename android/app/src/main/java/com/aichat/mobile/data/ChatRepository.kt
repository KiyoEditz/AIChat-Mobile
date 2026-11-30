package com.aichat.mobile.data

import android.content.Context
import com.aichat.mobile.data.backup.AiPackManager
import com.aichat.mobile.data.local.*
import com.aichat.mobile.data.remote.LlamaStreamingClient
import com.aichat.mobile.data.remote.SamplerConfig
import com.aichat.mobile.data.remote.StreamEvent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

class ChatRepository(
    private val context: Context,
    private val db: AppDatabase,
    private val llamaClient: LlamaStreamingClient,
    private val configStore: SecureConfigStore
) {
    private val charDao = db.characterDao()
    private val personaDao = db.personaDao()
    private val groupDao = db.groupDao()
    private val chatDao = db.chatDao()
    private val memoryDao = db.memoryDao()

    fun parseAlternates(jsonStr: String): List<String> {
        return runCatching {
            val arr = JSONArray(jsonStr)
            List(arr.length()) { idx -> arr.optString(idx, "") }
        }.getOrDefault(listOf(""))
    }

    fun encodeAlternates(list: List<String>): String {
        return JSONArray().apply { list.forEach { put(it) } }.toString()
    }

    fun activeText(msg: MessageEntity): String {
        val list = parseAlternates(msg.alternatesJson)
        return list.getOrElse(msg.activeAlternateIdx) { list.firstOrNull().orEmpty() }
    }

    suspend fun createPrivateSession(character: CharacterEntity): ChatSessionEntity {
        val sessionId = UUID.randomUUID().toString()
        val now = System.currentTimeMillis()
        val session = ChatSessionEntity(
            id = sessionId,
            type = "private",
            targetId = character.id,
            title = "New Chat",
            createdAt = now,
            updatedAt = now
        )
        chatDao.upsertSession(session)

        if (character.firstMessage.isNotBlank()) {
            val userName = resolveActiveUserName("private", character.id)
            val greeting = llamaClient.applyUserMacro(character.firstMessage, userName)
            chatDao.upsertMessage(
                MessageEntity(
                    id = UUID.randomUUID().toString(),
                    sessionId = sessionId,
                    role = "assistant",
                    speakerId = character.id,
                    alternatesJson = encodeAlternates(listOf(greeting)),
                    activeAlternateIdx = 0,
                    status = "DONE",
                    createdAt = now,
                    updatedAt = now
                )
            )
        }
        return session
    }

    suspend fun createGroupSession(group: ChatGroupEntity): ChatSessionEntity {
        val sessionId = UUID.randomUUID().toString()
        val now = System.currentTimeMillis()
        val session = ChatSessionEntity(
            id = sessionId,
            type = "group",
            targetId = group.id,
            title = "New Chat",
            createdAt = now,
            updatedAt = now
        )
        chatDao.upsertSession(session)
        return session
    }

    suspend fun resolveActiveUserName(scope: String, targetId: String): String {
        val mem = memoryDao.getMemory(scope, targetId)
        val personaId = mem?.activePersonaId
        if (!personaId.isNullOrBlank()) {
            personaDao.getById(personaId)?.let { return it.name }
        }
        return personaDao.getAllActive().firstOrNull()?.name ?: "User"
    }

    suspend fun buildPromptMessages(
        session: ChatSessionEntity,
        respondingCharacter: CharacterEntity,
        history: List<MessageEntity>
    ): List<Pair<String, String>> {
        val userName = resolveActiveUserName(session.type, session.targetId)
        val mem = memoryDao.getMemory(session.type, session.targetId)
        val allChars = charDao.getAllActive().associateBy { it.id }

        val sysBuilder = StringBuilder()
        if (respondingCharacter.systemPrompt.isNotBlank()) {
            sysBuilder.appendLine(llamaClient.applyUserMacro(respondingCharacter.systemPrompt, userName))
        }
        if (respondingCharacter.personality.isNotBlank()) {
            sysBuilder.appendLine("\n[Personality]\n${llamaClient.applyUserMacro(respondingCharacter.personality, userName)}")
        }
        if (respondingCharacter.scenario.isNotBlank()) {
            sysBuilder.appendLine("\n[Scenario]\n${llamaClient.applyUserMacro(respondingCharacter.scenario, userName)}")
        }
        if (respondingCharacter.exampleDialogue.isNotBlank()) {
            sysBuilder.appendLine("\n[Example Dialogue]\n${llamaClient.applyUserMacro(respondingCharacter.exampleDialogue, userName)}")
        }
        if (session.type == "group") {
            val group = groupDao.getById(session.targetId)
            if (group != null && group.scenario.isNotBlank()) {
                sysBuilder.appendLine("\n[Group Scenario]\n${llamaClient.applyUserMacro(group.scenario, userName)}")
            }
            sysBuilder.appendLine("\nRespond ONLY as ${respondingCharacter.name}. Do not speak for other characters or $userName.")
        }
        if (mem != null && mem.summary.isNotBlank()) {
            sysBuilder.appendLine("\n[Memory Summary]\n${llamaClient.applyUserMacro(mem.summary, userName)}")
        }

        val result = mutableListOf<Pair<String, String>>()
        result.add("system" to sysBuilder.toString().trim())

        for (msg in history.takeLast(30)) {
            val text = llamaClient.applyUserMacro(activeText(msg), userName)
            if (text.isBlank()) continue
            if (session.type == "group") {
                val speaker = if (msg.role == "user") userName else (allChars[msg.speakerId]?.name ?: respondingCharacter.name)
                result.add(msg.role to "[$speaker]: $text")
            } else {
                result.add(msg.role to text)
            }
        }
        return result
    }

    /**
     * Resolve which character speaks next in Group Chat (supports @Mention routing).
     */
    suspend fun resolveGroupResponder(group: ChatGroupEntity, userText: String): CharacterEntity? {
        val ids = runCatching {
            val arr = JSONArray(group.memberIdsJson)
            List(arr.length()) { arr.optString(it) }
        }.getOrDefault(emptyList())
        val members = ids.mapNotNull { charDao.getById(it) }
        if (members.isEmpty()) return null

        val mentioned = members.firstOrNull { char ->
            userText.contains("@${char.name}", ignoreCase = true)
        }
        return mentioned ?: members.random()
    }

    suspend fun streamAssistantReply(
        session: ChatSessionEntity,
        respondingCharacter: CharacterEntity,
        sampler: SamplerConfig,
        existingAssistantMsg: MessageEntity? = null,
        onStatusUpdate: (Boolean) -> Unit = {}
    ) {
        val baseUrl = configStore.baseUrl
        if (baseUrl.isBlank()) return

        val history = chatDao.getMessagesList(session.id)
        val promptHistory = if (existingAssistantMsg != null) {
            history.filter { it.id != existingAssistantMsg.id }
        } else {
            history
        }

        val promptMessages = buildPromptMessages(session, respondingCharacter, promptHistory)
        val requestId = UUID.randomUUID().toString()
        val now = System.currentTimeMillis()

        val targetMsg = existingAssistantMsg ?: MessageEntity(
            id = UUID.randomUUID().toString(),
            sessionId = session.id,
            role = "assistant",
            speakerId = respondingCharacter.id,
            alternatesJson = encodeAlternates(listOf("")),
            activeAlternateIdx = 0,
            status = "STREAMING",
            requestId = requestId,
            createdAt = now,
            updatedAt = now
        )

        val currentAlts = parseAlternates(targetMsg.alternatesJson).toMutableList()
        val activeIdx = if (existingAssistantMsg != null) {
            currentAlts.add("")
            currentAlts.lastIndex
        } else {
            0
        }

        chatDao.upsertMessage(
            targetMsg.copy(
                alternatesJson = encodeAlternates(currentAlts),
                activeAlternateIdx = activeIdx,
                status = "STREAMING",
                requestId = requestId,
                updatedAt = now
            )
        )

        val buffer = StringBuilder()
        var lastFlush = System.currentTimeMillis()
        onStatusUpdate(true)

        try {
            llamaClient.streamChatCompletion(
                baseUrl = baseUrl,
                apiKey = configStore.apiKey,
                model = configStore.modelAlias.ifBlank { "character1" },
                messages = promptMessages,
                sampler = sampler,
                requestId = requestId
            ).collect { event ->
                when (event) {
                    is StreamEvent.Token -> {
                        buffer.append(event.text)
                        val t = System.currentTimeMillis()
                        if (t - lastFlush >= 350L) {
                            currentAlts[activeIdx] = buffer.toString()
                            chatDao.updateStreamingContent(targetMsg.id, encodeAlternates(currentAlts), "STREAMING", t)
                            lastFlush = t
                        }
                    }
                    is StreamEvent.Done -> {
                        currentAlts[activeIdx] = buffer.toString()
                        chatDao.updateStreamingContent(targetMsg.id, encodeAlternates(currentAlts), "DONE")
                    }
                    is StreamEvent.Interrupted -> {
                        currentAlts[activeIdx] = buffer.toString()
                        chatDao.updateStreamingContent(targetMsg.id, encodeAlternates(currentAlts), "INTERRUPTED")
                    }
                }
            }
        } finally {
            onStatusUpdate(false)
        }
    }

    suspend fun recallInterruptedMessage(msg: MessageEntity): Boolean {
        val reqId = msg.requestId ?: return false
        val baseUrl = configStore.baseUrl.ifBlank { return false }
        val result = llamaClient.recallGeneration(baseUrl, configStore.apiKey, reqId).getOrNull() ?: return false
        if (result.content.isNotBlank()) {
            val alts = parseAlternates(msg.alternatesJson).toMutableList()
            val idx = msg.activeAlternateIdx.coerceIn(0, alts.lastIndex.coerceAtLeast(0))
            if (alts.isEmpty()) alts.add(result.content) else alts[idx] = result.content
            chatDao.updateStreamingContent(
                msg.id,
                encodeAlternates(alts),
                if (result.done) "DONE" else "INTERRUPTED"
            )
            return true
        }
        return false
    }

    suspend fun switchAlternate(msg: MessageEntity, delta: Int) {
        val alts = parseAlternates(msg.alternatesJson)
        if (alts.size <= 1) return
        val nextIdx = (msg.activeAlternateIdx + delta).coerceIn(0, alts.lastIndex)
        chatDao.upsertMessage(msg.copy(activeAlternateIdx = nextIdx, updatedAt = System.currentTimeMillis()))
    }

    suspend fun editMessage(msg: MessageEntity, newText: String) {
        val alts = parseAlternates(msg.alternatesJson).toMutableList()
        val idx = msg.activeAlternateIdx.coerceIn(0, alts.lastIndex.coerceAtLeast(0))
        if (alts.isEmpty()) alts.add(newText) else alts[idx] = newText
        chatDao.upsertMessage(msg.copy(alternatesJson = encodeAlternates(alts), updatedAt = System.currentTimeMillis()))
    }

    suspend fun summarizeSessionMemory(session: ChatSessionEntity): Result<MemoryEntity> = runCatching {
        val baseUrl = configStore.baseUrl.ifBlank { error("Backend URL belum diatur") }
        val history = chatDao.getMessagesList(session.id)
        val userName = resolveActiveUserName(session.type, session.targetId)
        val transcript = history.takeLast(25).joinToString("\n") { m ->
            val who = if (m.role == "user") userName else "Character"
            "[$who]: ${activeText(m)}"
        }
        val prompt = listOf(
            "system" to "Summarize the key facts, events, and relationship changes from this roleplay transcript concisely in 3-5 sentences.",
            "user" to transcript
        )
        val sb = StringBuilder()
        llamaClient.streamChatCompletion(
            baseUrl,
            configStore.apiKey,
            configStore.modelAlias.ifBlank { "character1" },
            prompt
        ).collect { ev ->
            if (ev is StreamEvent.Token) sb.append(ev.text)
        }
        val existing = memoryDao.getMemory(session.type, session.targetId)
        val updated = (existing ?: MemoryEntity(
            id = "${session.type}_${session.targetId}",
            scope = session.type,
            targetId = session.targetId
        )).copy(summary = sb.toString().trim(), updatedAt = System.currentTimeMillis())
        memoryDao.upsert(updated)
        updated
    }

    suspend fun exportAiPack(outputFile: File, optionalPassword: String?): Result<File> = withContext(Dispatchers.IO) {
        val staging = File(context.cacheDir, "aipack_export_${System.currentTimeMillis()}").apply { mkdirs() }
        try {
            val manifest = JSONObject().apply {
                put("formatVersion", 1)
                put("appVersion", "2.0.0")
                put("exportedAt", System.currentTimeMillis())
            }
            File(staging, "manifest.json").writeText(manifest.toString(2))

            val charsArr = JSONArray()
            charDao.getAllActive().forEach { c ->
                charsArr.put(JSONObject().apply {
                    put("id", c.id)
                    put("name", c.name)
                    put("gender", c.gender)
                    put("age", c.age)
                    put("avatarPath", c.avatarPath ?: "")
                    put("systemPrompt", c.systemPrompt)
                    put("personality", c.personality)
                    put("scenario", c.scenario)
                    put("firstMessage", c.firstMessage)
                    put("exampleDialogue", c.exampleDialogue)
                    put("updatedAt", c.updatedAt)
                })
            }
            File(staging, "characters.json").writeText(charsArr.toString(2))

            val groupsArr = JSONArray()
            groupDao.getAllActive().forEach { g ->
                groupsArr.put(JSONObject().apply {
                    put("id", g.id)
                    put("name", g.name)
                    put("scenario", g.scenario)
                    put("memberIdsJson", g.memberIdsJson)
                    put("updatedAt", g.updatedAt)
                })
            }
            File(staging, "groups.json").writeText(groupsArr.toString(2))

            val memoriesArr = JSONArray()
            memoryDao.getAllMemories().forEach { m ->
                memoriesArr.put(JSONObject().apply {
                    put("id", m.id)
                    put("scope", m.scope)
                    put("targetId", m.targetId)
                    put("factsJson", m.factsJson)
                    put("eventsJson", m.eventsJson)
                    put("summary", m.summary)
                    put("activePersonaId", m.activePersonaId ?: "")
                    put("updatedAt", m.updatedAt)
                })
            }
            File(staging, "memories.json").writeText(memoriesArr.toString(2))

            val personasArr = JSONArray()
            personaDao.getAllActive().forEach { p ->
                personasArr.put(JSONObject().apply {
                    put("id", p.id)
                    put("name", p.name)
                    put("gender", p.gender)
                    put("age", p.age)
                    put("height", p.height)
                    put("weight", p.weight)
                    put("extraAttributesJson", p.extraAttributesJson)
                })
            }
            File(staging, "personas.json").writeText(personasArr.toString(2))

            val sessionsArr = JSONArray()
            chatDao.getAllSessions().forEach { s ->
                sessionsArr.put(JSONObject().apply {
                    put("id", s.id)
                    put("type", s.type)
                    put("targetId", s.targetId)
                    put("title", s.title)
                    put("createdAt", s.createdAt)
                    put("updatedAt", s.updatedAt)
                })
            }
            File(staging, "sessions.json").writeText(sessionsArr.toString(2))

            val msgsArr = JSONArray()
            chatDao.getAllMessages().forEach { m ->
                msgsArr.put(JSONObject().apply {
                    put("id", m.id)
                    put("sessionId", m.sessionId)
                    put("role", m.role)
                    put("speakerId", m.speakerId ?: "")
                    put("alternatesJson", m.alternatesJson)
                    put("activeAlternateIdx", m.activeAlternateIdx)
                    put("status", m.status)
                    put("createdAt", m.createdAt)
                })
            }
            File(staging, "messages.json").writeText(msgsArr.toString(2))

            AiPackManager.exportToAiPack(staging, outputFile, optionalPassword)
        } finally {
            staging.deleteRecursively()
        }
    }

    suspend fun importAiPack(inputFile: File, password: String?): Result<Int> = withContext(Dispatchers.IO) {
        val extractDir = File(context.cacheDir, "aipack_import_${System.currentTimeMillis()}")
        try {
            AiPackManager.importFromAiPack(inputFile, extractDir, password).getOrThrow()
            var importedCount = 0

            val charsFile = File(extractDir, "characters.json")
            if (charsFile.exists()) {
                val arr = JSONArray(charsFile.readText())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    charDao.upsert(
                        CharacterEntity(
                            id = o.getString("id"),
                            name = o.getString("name"),
                            gender = o.optString("gender", ""),
                            age = o.optString("age", ""),
                            avatarPath = o.optString("avatarPath").takeIf { it.isNotBlank() },
                            systemPrompt = o.optString("systemPrompt", ""),
                            personality = o.optString("personality", ""),
                            scenario = o.optString("scenario", ""),
                            firstMessage = o.optString("firstMessage", ""),
                            exampleDialogue = o.optString("exampleDialogue", ""),
                            updatedAt = o.optLong("updatedAt", System.currentTimeMillis())
                        )
                    )
                    importedCount++
                }
            }

            val personasFile = File(extractDir, "personas.json")
            if (personasFile.exists()) {
                val arr = JSONArray(personasFile.readText())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    personaDao.upsert(
                        PersonaEntity(
                            id = o.getString("id"),
                            name = o.getString("name"),
                            gender = o.optString("gender", "Male"),
                            age = if (o.isNull("age")) null else o.optInt("age"),
                            height = if (o.isNull("height")) null else o.optInt("height"),
                            weight = if (o.isNull("weight")) null else o.optInt("weight"),
                            extraAttributesJson = o.optString("extraAttributesJson", "{}")
                        )
                    )
                }
            }

            val groupsFile = File(extractDir, "groups.json")
            if (groupsFile.exists()) {
                val arr = JSONArray(groupsFile.readText())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    groupDao.upsert(
                        ChatGroupEntity(
                            id = o.getString("id"),
                            name = o.getString("name"),
                            scenario = o.optString("scenario", ""),
                            memberIdsJson = o.optString("memberIdsJson", "[]"),
                            updatedAt = o.optLong("updatedAt", System.currentTimeMillis())
                        )
                    )
                }
            }

            val memoriesFile = File(extractDir, "memories.json")
            if (memoriesFile.exists()) {
                val arr = JSONArray(memoriesFile.readText())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    memoryDao.upsert(
                        MemoryEntity(
                            id = o.getString("id"),
                            scope = o.optString("scope", "private"),
                            targetId = o.optString("targetId", ""),
                            factsJson = o.optString("factsJson", "[]"),
                            eventsJson = o.optString("eventsJson", "[]"),
                            summary = o.optString("summary", ""),
                            activePersonaId = o.optString("activePersonaId").takeIf { it.isNotBlank() },
                            updatedAt = o.optLong("updatedAt", System.currentTimeMillis())
                        )
                    )
                }
            }

            val sessionsFile = File(extractDir, "sessions.json")
            if (sessionsFile.exists()) {
                val arr = JSONArray(sessionsFile.readText())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    chatDao.upsertSession(
                        ChatSessionEntity(
                            id = o.getString("id"),
                            type = o.getString("type"),
                            targetId = o.getString("targetId"),
                            title = o.optString("title", "Imported Chat"),
                            createdAt = o.optLong("createdAt", System.currentTimeMillis()),
                            updatedAt = o.optLong("updatedAt", System.currentTimeMillis())
                        )
                    )
                }
            }

            val msgsFile = File(extractDir, "messages.json")
            if (msgsFile.exists()) {
                val arr = JSONArray(msgsFile.readText())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    chatDao.upsertMessage(
                        MessageEntity(
                            id = o.getString("id"),
                            sessionId = o.getString("sessionId"),
                            role = o.getString("role"),
                            speakerId = o.optString("speakerId").takeIf { it.isNotBlank() },
                            alternatesJson = o.optString("alternatesJson", "[]"),
                            activeAlternateIdx = o.optInt("activeAlternateIdx", 0),
                            status = o.optString("status", "DONE"),
                            createdAt = o.optLong("createdAt", System.currentTimeMillis())
                        )
                    )
                }
            }
            Result.success(importedCount)
        } catch (e: Exception) {
            Result.failure(e)
        } finally {
            extractDir.deleteRecursively()
        }
    }
}
