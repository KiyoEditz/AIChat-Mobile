package com.aichat.mobile.data.backup

import net.lingala.zip4j.ZipFile
import net.lingala.zip4j.model.ZipParameters
import net.lingala.zip4j.model.enums.EncryptionMethod
import java.io.File

/**
 * Handles .AIPack (ZIP) export & import with optional AES-256 password encryption.
 */
object AiPackManager {

    fun exportToAiPack(
        stagingDir: File,
        outputFile: File,
        optionalPassword: String?
    ): Result<File> = runCatching {
        if (outputFile.exists()) outputFile.delete()
        val passwordChars = optionalPassword?.takeIf { it.isNotEmpty() }?.toCharArray()
        val zipFile = if (passwordChars != null) {
            ZipFile(outputFile, passwordChars)
        } else {
            ZipFile(outputFile)
        }

        val params = ZipParameters().apply {
            if (passwordChars != null) {
                isEncryptFiles = true
                encryptionMethod = EncryptionMethod.AES
            }
        }

        stagingDir.listFiles()?.forEach { entry ->
            if (entry.isDirectory) {
                zipFile.addFolder(entry, params)
            } else {
                zipFile.addFile(entry, params)
            }
        }
        outputFile
    }

    fun isEncrypted(aiPackFile: File): Boolean {
        return runCatching { ZipFile(aiPackFile).isEncrypted }.getOrDefault(false)
    }

    fun importFromAiPack(
        aiPackFile: File,
        extractDir: File,
        password: String?
    ): Result<File> = runCatching {
        if (!extractDir.exists()) extractDir.mkdirs()
        val zipFile = ZipFile(aiPackFile)
        if (zipFile.isEncrypted) {
            require(!password.isNullOrEmpty()) { "Password required for encrypted .AIPack" }
            zipFile.setPassword(password.toCharArray())
        }
        zipFile.extractAll(extractDir.absolutePath)
        extractDir
    }
}
