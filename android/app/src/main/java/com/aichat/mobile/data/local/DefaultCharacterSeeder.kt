package com.aichat.mobile.data.local

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * Seeds default public characters from assets/default_characters/
 * on first launch so the app is never completely empty.
 * (Strictly excludes any private .gitignore characters.)
 */
object DefaultCharacterSeeder {

    suspend fun seedIfEmpty(context: Context, db: AppDatabase) = withContext(Dispatchers.IO) {
        val dao = db.characterDao()
        if (dao.getAllActive().isNotEmpty()) return@withContext

        val assetFiles = runCatching {
            context.assets.list("default_characters").orEmpty()
        }.getOrDefault(emptyArray())

        for (fileName in assetFiles) {
            if (!fileName.endsWith(".json")) continue
            runCatching {
                val raw = context.assets.open("default_characters/$fileName")
                    .bufferedReader(Charsets.UTF_8)
                    .use { it.readText() }
                val json = JSONObject(raw)
                val id = json.optString("id").ifBlank { return@runCatching }
                val name = json.optString("name").ifBlank { "Character" }
                dao.upsert(
                    CharacterEntity(
                        id = id,
                        name = name,
                        gender = json.optString("gender", ""),
                        age = json.optString("age", ""),
                        avatarPath = json.optString("avatar").takeIf { it.isNotBlank() },
                        systemPrompt = json.optString("systemPrompt", ""),
                        personality = json.optString("personality", ""),
                        scenario = json.optString("scenario", ""),
                        firstMessage = json.optString("firstMessage", ""),
                        exampleDialogue = json.optString("exampleDialogue", ""),
                        updatedAt = System.currentTimeMillis()
                    )
                )
            }
        }
    }
}
