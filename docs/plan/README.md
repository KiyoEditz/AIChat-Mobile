# Rencana Migrasi & Arsitektur Native (`docs/plan/`)

Selamat datang di cetak biru pengembangan **AI Character Chat** versi **Native Mobile (Android)** dan **Native Desktop (Windows `.exe`)**. Seluruh dokumentasi rencana dibagi menjadi beberapa file modular yang saling terhubung agar setiap aspek teknis dapat dijelaskan secara mendalam.

---

## 📚 Daftar Dokumen Rencana

| Dokumen | Fokus Pembahasan |
|---|---|
| **[architecture.md](architecture.md)** | Struktur Monorepo (gaya modular Chromium), pilihan stack (**Kotlin + Jetpack Compose** untuk Android, **Flutter** untuk Windows `.exe`), prinsip privasi zero-server-dev, dan arsip `legacy/`. |
| **[kaggle-and-streaming.md](kaggle-and-streaming.md)** | Integrasi **Kaggle REST API v1** tanpa package Python `kaggle`, penghapusan jalur Colab, **SSE Streaming**, **Foreground Service**, dan mekanisme **Gateway Recall (`requestId` + `done`)** anti-terpotong. |
| **[network-sync.md](network-sync.md)** | Sinkronisasi **PC ↔ Android** & **HP ↔ HP** via jaringan lokal/QR Code berukuran besar, *Ephemeral Security Token*, pengecekan duplikat/diff SHA-256, dan transfer *resumable*. |
| **[features-and-ui.md](features-and-ui.md)** | Paritas 100% fitur web (Karakter, Persona, Private & Group Chat, Memory, Sampler DRY), tipografi bubble editorial, menu **Accessibility** (Auto-Translate UI & Image Provider), dan **Rich Notifications**. |
| **[database-and-aipack.md](database-and-aipack.md)** | Skema database **SQLite** (Room di Android / SQLite di Flutter) dan spesifikasi arsip **`.AIPack`** (ZIP + sandi enkripsi **AES-256** opsional yang selalu aktif). |
| **[cicd-and-release.md](cicd-and-release.md)** | Pipeline **GitHub Actions** (`.github/workflows/release.yml`), deteksi perubahan file (`"there is no file updated"`), publikasi `.apk` + `.exe` + `SHA256SUMS.txt`, dan pencegahan *false positive* antivirus. |

---

## Ringkasan Keputusan Inti

1. **Tanpa Web-Wrapper & Tanpa MongoDB:** Aplikasi Android berjalan native murni (Kotlin + Jetpack Compose), Desktop `.exe` memakai Flutter, dan seluruh data tetap milik user sepenuhnya (SQLite lokal + Sync via Network QR).
2. **Kaggle-Only:** Jalur Google Colab dihapus; seluruh remote GPU memakai Kaggle Token via HTTP REST API.
3. **Accessibility-First:** Opsi terjemahan UI otomatis (berbasis package) dan penggantian provider gambar (default Pinterest) ditempatkan di menu **Settings → Accessibility**.
4. **Otomatisasi Release:** GitHub Actions hanya mem-build artefak jika ada perubahan file pada rilis baru, lalu mengunggah `.apk`, `.exe`, source, dan `SHA256SUMS.txt`.
