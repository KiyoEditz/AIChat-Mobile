package com.aichat.mobile.data.local

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

@Dao
interface CharacterDao {
    @Query("SELECT * FROM characters WHERE deletedAt IS NULL ORDER BY updatedAt DESC")
    fun observeAll(): Flow<List<CharacterEntity>>

    @Query("SELECT * FROM characters WHERE deletedAt IS NULL")
    suspend fun getAllActive(): List<CharacterEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(character: CharacterEntity)

    @Query("UPDATE characters SET deletedAt = :timestamp, updatedAt = :timestamp WHERE id = :id")
    suspend fun softDelete(id: String, timestamp: Long = System.currentTimeMillis())
}

@Dao
interface PersonaDao {
    @Query("SELECT * FROM personas WHERE deletedAt IS NULL ORDER BY updatedAt DESC")
    fun observeAll(): Flow<List<PersonaEntity>>

    @Query("SELECT * FROM personas WHERE deletedAt IS NULL")
    suspend fun getAllActive(): List<PersonaEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(persona: PersonaEntity)
}

@Dao
interface ChatDao {
    @Query("SELECT * FROM chat_sessions WHERE targetId = :targetId AND deletedAt IS NULL ORDER BY updatedAt DESC")
    fun observeSessions(targetId: String): Flow<List<ChatSessionEntity>>

    @Query("SELECT * FROM messages WHERE sessionId = :sessionId ORDER BY createdAt ASC")
    fun observeMessages(sessionId: String): Flow<List<MessageEntity>>

    @Query("SELECT * FROM messages WHERE status = 'INTERRUPTED' AND requestId IS NOT NULL")
    suspend fun getInterruptedWithRequestId(): List<MessageEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertSession(session: ChatSessionEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertMessage(message: MessageEntity)

    @Query("UPDATE messages SET alternatesJson = :alternatesJson, status = :status, updatedAt = :updatedAt WHERE id = :messageId")
    suspend fun updateStreamingContent(
        messageId: String,
        alternatesJson: String,
        status: String,
        updatedAt: Long = System.currentTimeMillis()
    )

    @Query("DELETE FROM messages WHERE id = :messageId")
    suspend fun deleteMessage(messageId: String)
}

@Dao
interface MemoryDao {
    @Query("SELECT * FROM memories WHERE scope = :scope AND targetId = :targetId LIMIT 1")
    suspend fun getMemory(scope: String, targetId: String): MemoryEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(memory: MemoryEntity)
}

@Dao
interface NotificationDao {
    @Query("SELECT id FROM read_notifications")
    suspend fun getReadIds(): List<String>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun markRead(entity: ReadNotificationEntity)
}
