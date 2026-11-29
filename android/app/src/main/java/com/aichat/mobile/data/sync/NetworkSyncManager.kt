package com.aichat.mobile.data.sync

import android.graphics.Bitmap
import android.graphics.Color
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import org.json.JSONObject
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
}

/**
 * Generates high-contrast large QR Codes (>= 240dp) with ephemeral tokens and SHA-256 diff helpers.
 */
object NetworkSyncManager {

    fun generateEphemeralToken(): String {
        val bytes = ByteArray(32)
        SecureRandom().nextBytes(bytes)
        return "ephem_" + bytes.joinToString("") { "%02x".format(it) }
    }

    fun sha256(content: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(content.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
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
}
