package com.aichat.mobile.data.sync

import android.graphics.Bitmap
import android.graphics.Color
import com.aichat.mobile.data.local.*
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import kotlinx.coroutines.*
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.Inet4Address
import java.net.NetworkInterface
import java.net.ServerSocket
import java.security.MessageDigest
import java.security.SecureRandom

data class SyncQrPayload(
    val url: String,
    val token: String,
    val expiresAt: Long,
    val deviceName: String
) {
    fun toJsonString(): String = JSONObject().apply {
        put("url", url)
        put("token", token)
        put("expiresAt", expiresAt)
        put("deviceName", deviceName)
    }.toString()

    companion object {
        fun fromJson(raw: String): SyncQrPayload? = runCatching {
            val o = JSONObject(raw)
            SyncQrPayload(
                url = o.getString("url"),
                token = o.getString("token"),
                expiresAt = o.getLong("expiresAt"),
                deviceName = o.optString("deviceName", "Peer")
            )
        }.getOrNull()
    }
}

/**
 * Real Network QR Sync:
 * - Receiver opens ephemeral local HTTP ServerSocket + high-contrast >=240dp QR Code
 * - Validates Bearer Ephemeral Token (5-minute TTL)
 * - Performs SHA-256 manifest diff & atomic per-item SQLite upsert
 */
object NetworkSyncManager {

    private var activeServer: ServerSocket? = null
    private var serverJob: Job? = null

    fun generateEphemeralToken(): String {
        val bytes = ByteArray(32)
        SecureRandom().nextBytes(bytes)
        return "ephem_" + bytes.joinToString("") { "%02x".format(it) }
    }

    fun sha256(content: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(content.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun getLocalIpAddress(): String {
        runCatching {
            NetworkInterface.getNetworkInterfaces().toList().forEach { intf ->
                intf.inetAddresses.toList().forEach { addr ->
                    if (!addr.isLoopbackAddress && addr is Inet4Address) {
                        return addr.hostAddress ?: "127.0.0.1"
                    }
                }
            }
        }
        return "127.0.0.1"
    }

    fun generateQrBitmap(payload: SyncQrPayload, sizePx: Int = 720): Bitmap {
        val hints = mapOf(
            EncodeHintType.MARGIN to 2,
            EncodeHintType.CHARACTER_SET to "UTF-8"
        )
        val bitMatrix = QRCodeWriter().encode(payload.toJsonString(), BarcodeFormat.QR_CODE, sizePx, sizePx, hints)
        val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.RGB_565)
        for (x in 0 until sizePx) {
            for (y in 0 until sizePx) {
                bitmap.setPixel(x, y, if (bitMatrix[x, y]) Color.BLACK else Color.WHITE)
            }
        }
        return bitmap
    }

    fun startReceiverServer(
        db: AppDatabase,
        scope: CoroutineScope,
        onItemReceived: (String) -> Unit
    ): SyncQrPayload {
        stopReceiverServer()
        val server = ServerSocket(0)
        activeServer = server
        val token = generateEphemeralToken()
        val expiresAt = System.currentTimeMillis() + 300_000L
        val ip = getLocalIpAddress()

        serverJob = scope.launch(Dispatchers.IO) {
            while (isActive && !server.isClosed) {
                runCatching {
                    val socket = server.accept()
                    launch {
                        socket.use { s ->
                            val reader = BufferedReader(InputStreamReader(s.getInputStream()))
                            val reqLine = reader.readLine() ?: return@launch
                            var contentLength = 0
                            var authHeader = ""
                            while (true) {
                                val line = reader.readLine() ?: break
                                if (line.isEmpty()) break
                                if (line.startsWith("Content-Length:", ignoreCase = true)) {
                                    contentLength = line.substringAfter(":").trim().toIntOrNull() ?: 0
                                } else if (line.startsWith("Authorization:", ignoreCase = true)) {
                                    authHeader = line.substringAfter(":").trim()
                                }
                            }
                            val out = s.getOutputStream()
                            if (System.currentTimeMillis() > expiresAt || authHeader != "Bearer $token") {
                                val err = """{"ok":false,"error":"Unauthorized or expired"}"""
                                out.write("HTTP/1.1 401 Unauthorized\r\nContent-Length: ${err.length}\r\n\r\n$err".toByteArray())
                                out.flush()
                                return@launch
                            }

                            val bodyChars = CharArray(contentLength)
                            var read = 0
                            while (read < contentLength) {
                                val r = reader.read(bodyChars, read, contentLength - read)
                                if (r == -1) break
                                read += r
                            }
                            val body = String(bodyChars, 0, read)
                            val path = reqLine.split(" ").getOrNull(1).orEmpty()

                            val respJson = when {
                                path.endsWith("/manifest") -> handleManifestDiff(db, body)
                                path.endsWith("/item") -> handleAtomicItem(db, body, onItemReceived)
                                else -> """{"ok":true}"""
                            }
                            val respBytes = respJson.toByteArray(Charsets.UTF_8)
                            out.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: ${respBytes.size}\r\n\r\n".toByteArray())
                            out.write(respBytes)
                            out.flush()
                        }
                    }
                }
            }
        }

        return SyncQrPayload(
            url = "http://$ip:${server.localPort}/sync",
            token = token,
            expiresAt = expiresAt,
            deviceName = "Android-Device"
        )
    }

    fun stopReceiverServer() {
        serverJob?.cancel()
        runCatching { activeServer?.close() }
        activeServer = null
    }

    private suspend fun handleManifestDiff(db: AppDatabase, body: String): String {
        val incoming = JSONArray(body)
        val existingChars = db.characterDao().getAllActive().associateBy { it.id }
        val neededIds = JSONArray()
        for (i in 0 until incoming.length()) {
            val item = incoming.getJSONObject(i)
            val id = item.getString("id")
            val hash = item.optString("sha256", "")
            val local = existingChars[id]
            if (local == null || (hash.isNotEmpty() && local.sha256 != hash)) {
                neededIds.put(id)
            }
        }
        return JSONObject().put("neededIds", neededIds).toString()
    }

    private suspend fun handleAtomicItem(
        db: AppDatabase,
        body: String,
        onItemReceived: (String) -> Unit
    ): String {
        val o = JSONObject(body)
        val type = o.optString("type")
        val data = o.getJSONObject("data")
        if (type == "character") {
            val id = data.getString("id")
            val name = data.getString("name")
            db.characterDao().upsert(
                CharacterEntity(
                    id = id,
                    name = name,
                    avatarPath = data.optString("avatarPath").takeIf { it.isNotBlank() },
                    systemPrompt = data.optString("systemPrompt", ""),
                    personality = data.optString("personality", ""),
                    firstMessage = data.optString("firstMessage", ""),
                    sha256 = data.optString("sha256", ""),
                    updatedAt = data.optLong("updatedAt", System.currentTimeMillis())
                )
            )
            onItemReceived("Karakter: $name")
        }
        return """{"ok":true}"""
    }

    suspend fun sendCharactersToPeer(
        db: AppDatabase,
        qrPayload: SyncQrPayload,
        http: OkHttpClient = OkHttpClient()
    ): Result<Int> = withContext(Dispatchers.IO) {
        runCatching {
            val chars = db.characterDao().getAllActive()
            val manifest = JSONArray().apply {
                chars.forEach { c ->
                    val hash = c.sha256.ifBlank { sha256(c.name + c.systemPrompt + c.personality) }
                    put(JSONObject().put("id", c.id).put("sha256", hash))
                }
            }
            val manifestReq = Request.Builder()
                .url("${qrPayload.url}/manifest")
                .header("Authorization", "Bearer ${qrPayload.token}")
                .post(manifest.toString().toRequestBody("application/json".toMediaType()))
                .build()
            val neededSet = http.newCall(manifestReq).execute().use { resp ->
                if (!resp.isSuccessful) error("Manifest HTTP ${resp.code}")
                val arr = JSONObject(resp.body?.string() ?: "{}").optJSONArray("neededIds") ?: JSONArray()
                (0 until arr.length()).map { arr.getString(it) }.toSet()
            }

            var sent = 0
            for (c in chars) {
                if (c.id !in neededSet) continue
                val hash = c.sha256.ifBlank { sha256(c.name + c.systemPrompt + c.personality) }
                val payload = JSONObject().put("type", "character").put(
                    "data",
                    JSONObject().apply {
                        put("id", c.id)
                        put("name", c.name)
                        put("avatarPath", c.avatarPath ?: "")
                        put("systemPrompt", c.systemPrompt)
                        put("personality", c.personality)
                        put("firstMessage", c.firstMessage)
                        put("sha256", hash)
                        put("updatedAt", c.updatedAt)
                    }
                )
                val itemReq = Request.Builder()
                    .url("${qrPayload.url}/item")
                    .header("Authorization", "Bearer ${qrPayload.token}")
                    .post(payload.toString().toRequestBody("application/json".toMediaType()))
                    .build()
                http.newCall(itemReq).execute().use { if (it.isSuccessful) sent++ }
            }
            sent
        }
    }
}
