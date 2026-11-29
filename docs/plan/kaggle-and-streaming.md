# Kaggle-Only Remote & Streaming Anti-Terpotong

> Kembali ke [Indeks Rencana](README.md) | Sebelumnya: [architecture.md](architecture.md)

---

## 1. Penghapusan Colab & Penggunaan Kaggle REST API Murni

Jalur Google Colab (`Collab-Llama*.py`) dipindahkan ke arsip (`legacy/`) dan dihapus dari alur aktif aplikasi. Aplikasi Android dan Desktop sepenuhnya menggunakan **Kaggle GPU (`T4 x2`)**.

Berdasarkan implementasi di `kaggle-kernel/orchestrator.js`, aplikasi **tidak perlu membungkus Python atau package `kaggle`**. Seluruh kontrol dilakukan lewat **Kaggle REST API v1** menggunakan header `Authorization: Basic base64(username:key)`:

| Aksi | Endpoint Kaggle REST API v1 |
|---|---|
| **Push & Start Notebook** | `POST https://www.kaggle.com/api/v1/kernels/push` |
| **Cek Status Kernel** | `GET https://www.kaggle.com/api/v1/kernels/status?userName=<user>&kernelSlug=aichat-kaggle-server` |
| **Ambil URL Tunnel** | `GET https://www.kaggle.com/api/v1/datasets/download/<user>/aichat-kaggle-tunnel/tunnel_state.json` |
| **Heartbeat & Shutdown** | `GET /__aichat_admin/heartbeat` (tiap 60 detik) & `POST /__aichat_admin/shutdown` ke URL `trycloudflare.com` |

Di Android, **Kaggle Username** dan **Kaggle Key** (bisa diisi manual atau impor `kaggle.json`) disimpan aman di **Android Keystore (`EncryptedSharedPreferences`)**.

---

## 2. SSE Streaming & Kaggle Gateway Recall (`requestId`)

Untuk mengatasi koneksi seluler yang sering putus di tengah generasi teks:

```mermaid
sequenceDiagram
  participant App as Android / Desktop
  participant GW as Kaggle Gateway (main.py :8080)
  participant Llama as llama-server (:8081)

  App->>GW: POST /v1/chat/completions (stream: true, x-request-id: UUID)
  GW->>Llama: Forward request
  loop Token Streaming
    Llama-->>GW: Token chunk
    GW-->>GW: Buffer teks + status done=false
    GW-->>App: SSE Token chunk
    App-->>App: Flush ke SQLite tiap ~400ms
  end
  Note over App,GW: Koneksi HP tiba-tiba terputus!
  Llama-->>GW: Selesaikan sisa generasi sampai [DONE]
  GW-->>GW: Simpan hasil utuh + done=true (TTL 15 menit)
  Note over App,GW: HP online kembali
  App->>GW: GET /__aichat_admin/generation/<UUID>
  GW-->>App: Kembalikan teks lengkap + status done=true
```

### Lapisan Perlindungan di Client (Android):
1. **Unique `requestId`:** Setiap generasi chat diberi UUID unik sebelum dikirim ke Kaggle Gateway.
2. **Android Foreground Service:** Selama streaming berjalan, tampilkan notifikasi ringan (*"AI sedang menulis..."*) agar OS tidak membunuh socket saat layar mati atau user pindah aplikasi.
3. **Incremental SQLite Flush:** Teks parsial disimpan berkala ke SQLite dengan status `STREAMING` (atau `INTERRUPTED` jika putus).
4. **Auto-Recall:** Saat koneksi kembali atau user menekan **"Muat Ulang / Recall"**, aplikasi memeriksa status `requestId` di Kaggle Gateway. Jika sudah selesai (`done: true`), bubble langsung diperbarui dengan teks utuh tanpa mengulang komputasi GPU.
