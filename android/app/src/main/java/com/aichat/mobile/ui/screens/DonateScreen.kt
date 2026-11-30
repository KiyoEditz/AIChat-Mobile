package com.aichat.mobile.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aichat.mobile.ui.theme.LocalAiTokens

/**
 * Exact port of AI Chat/public/donate.html (Support & Donations page).
 */
@Composable
fun DonateScreen(
    onBack: () -> Unit,
    onCopied: (String) -> Unit
) {
    val t = LocalAiTokens.current
    val clipboard = LocalClipboardManager.current

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(t.bgPrimary)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .border(1.dp, t.borderColor, RoundedCornerShape(8.dp))
                    .clickable { onBack() },
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = t.textSecondary)
            }
            Spacer(modifier = Modifier.width(12.dp))
            Text("Support & Donations", fontSize = 18.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(t.bgSecondary, RoundedCornerShape(12.dp))
                .border(1.dp, t.borderColor, RoundedCornerShape(12.dp))
                .padding(18.dp)
        ) {
            Text("SUPPORT THE CREATOR", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = t.accentPrimary)
            Spacer(modifier = Modifier.height(6.dp))
            Text("Dukung Pengembangan AI Chat", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                "Aplikasi ini dibuat dan dikembangkan secara independen serta dapat digunakan secara gratis. Dukunganmu sangat berarti untuk riset Kaggle dan pengembangan fitur selanjutnya.",
                fontSize = 13.sp,
                color = t.textSecondary
            )
        }

        DonateCard(
            badge = "Indonesia",
            title = "Saweria",
            handle = "@KiyoEditz",
            desc = "QRIS, GoPay, OVO, Dana, LinkAja, ShopeePay, dan transfer bank.",
            url = "https://saweria.co/KiyoEditz",
            onCopy = {
                clipboard.setText(AnnotatedString(it))
                onCopied("Link Saweria disalin")
            }
        )

        DonateCard(
            badge = "Global",
            title = "Ko-fi",
            handle = "@kiyoeditz",
            desc = "PayPal, Credit Card, or Debit Card.",
            url = "https://ko-fi.com/kiyoeditz",
            onCopy = {
                clipboard.setText(AnnotatedString(it))
                onCopied("Link Ko-fi disalin")
            }
        )

        DonateCard(
            badge = "Under Review",
            title = "GitHub Sponsors",
            handle = "KiyoEditz",
            desc = "Saat ini akun sponsor masih dalam tahap peninjauan.",
            url = null,
            onCopy = {}
        )

        Button(
            onClick = onBack,
            colors = ButtonDefaults.buttonColors(containerColor = t.accentPrimary, contentColor = t.textOnAccent)
        ) {
            Text("← Kembali ke Aplikasi Chat")
        }
    }
}

@Composable
private fun DonateCard(
    badge: String,
    title: String,
    handle: String,
    desc: String,
    url: String?,
    onCopy: (String) -> Unit
) {
    val t = LocalAiTokens.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(t.bgSecondary, RoundedCornerShape(12.dp))
            .border(1.dp, t.borderColor, RoundedCornerShape(12.dp))
            .padding(16.dp)
    ) {
        Text(badge, fontSize = 11.sp, color = t.textMuted)
        Spacer(modifier = Modifier.height(4.dp))
        Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = t.textPrimary)
        Text(handle, fontSize = 12.sp, color = t.accentPrimary)
        Spacer(modifier = Modifier.height(6.dp))
        Text(desc, fontSize = 13.sp, color = t.textSecondary)
        Spacer(modifier = Modifier.height(10.dp))
        if (url != null) {
            OutlinedButton(onClick = { onCopy(url) }) {
                Text("Salin Link")
            }
        } else {
            OutlinedButton(onClick = {}, enabled = false) {
                Text("Segera Hadir")
            }
        }
    }
}
