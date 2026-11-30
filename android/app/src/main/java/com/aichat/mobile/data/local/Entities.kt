package com.aichat.mobile.data.local

import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.PrimaryKey

@Entity(tableName = "characters")
data class CharacterEntity(
    @PrimaryKey val id: String,
    val name: String,
    val gender: String = "",
    val age: String = "",
    val avatarPath: String? = null,
    val systemPrompt: String = "",
    val personality: String = "",
    val scenario: String = "",
    val firstMessage: String = "",
    val exampleDialogue: String = "",
    val sha256: String = "",
    val updatedAt: Long = System.currentTimeMillis(),
    val deletedAt: Long? = null
)

@Entity(tableName = "personas")
data class PersonaEntity(
    @PrimaryKey val id: String,
    val name: String,
    val avatarPath: String? = null,
    val age: Int? = null,
    val gender: String = "Male",
    val height: Int? = null,
    val weight: Int? = null,
    val extraAttributesJson: String = "{}",
    val sha256: String = "",
    val updatedAt: Long = System.currentTimeMillis(),
    val deletedAt: Long? = null
)

@Entity(tableName = "chat_groups")
data class ChatGroupEntity(
    @PrimaryKey val id: String,
    val name: String,
    val scenario: String = "",
    val avatarPath: String? = null,
    val memberIdsJson: String = "[]",
    val activePersonaId: String? = null,
    val updatedAt: Long = System.currentTimeMillis(),
    val deletedAt: Long? = null
)

@Entity(tableName = "chat_sessions")
data class ChatSessionEntity(
    @PrimaryKey val id: String,
    val type: String, // "private" | "group"
    val targetId: String, // characterId or groupId
    val title: String = "New Chat",
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
    val deletedAt: Long? = null
)

@Entity(
    tableName = "messages",
    foreignKeys = [
        ForeignKey(
            entity = ChatSessionEntity::class,
            parentColumns = ["id"],
            childColumns = ["sessionId"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index("sessionId")]
)
data class MessageEntity(
    @PrimaryKey val id: String,
    val sessionId: String,
    val role: String, // "user" | "assistant" | "system"
    val speakerId: String? = null,
    val alternatesJson: String = "[]", // JSON array of strings
    val activeAlternateIdx: Int = 0,
    val status: String = "DONE", // "DONE" | "STREAMING" | "INTERRUPTED"
    val requestId: String? = null, // Used for Kaggle Gateway Recall
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis()
)

@Entity(tableName = "memories")
data class MemoryEntity(
    @PrimaryKey val id: String,
    val scope: String, // "private" | "group"
    val targetId: String,
    val factsJson: String = "[]",
    val eventsJson: String = "[]",
    val summary: String = "",
    val activePersonaId: String? = null,
    val updatedAt: Long = System.currentTimeMillis()
)

@Entity(tableName = "read_notifications")
data class ReadNotificationEntity(
    @PrimaryKey val id: String,
    val readAt: Long = System.currentTimeMillis()
)
