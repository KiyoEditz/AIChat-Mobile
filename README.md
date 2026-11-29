# AI Character Chat — Native Android & Windows Desktop

Aplikasi obrolan roleplay *local-first* **100% Native** (tanpa web-wrapper) yang terhubung langsung ke server **`llama-server` (`llama.cpp`)** di **Kaggle GPU (`T4 x2`)** melalui Cloudflare Tunnel.

---

## Arsitektur Monorepo

- **`android/`** — Aplikasi **Android Native (Kotlin + Jetpack Compose)** dengan Room SQLite, OkHttp SSE Streaming, Foreground Service, Android Keystore, ZXing QR Sync, `.AIPack` AES-256 (`zip4j`), dan ML Kit On-Device Translation.
- **`desktop/`** — Aplikasi **Windows Desktop Native (Flutter)** dengan UI sidebar & bubble editorial, dikemas menjadi **Standalone Installer (`AIChat-Setup-x64.exe`)** dan **Portable Single-EXE (`AIChat-Portable-x64.exe`)**.
- **`kaggle-kernel/`** — Gateway Kaggle (`main.py`) dengan dukungan **Recall (`x-request-id`)** agar balasan AI tidak terpotong jika koneksi seluler putus.
- **`assets/`** — Karakter default publik (`default_characters/`) dan 12 paket bahasa UI (`lang/`).
- **`docs/plan/`** — Cetak biru arsitektur, protokol QR Sync, `.AIPack`, dan pipeline CI/CD.

---

## Fitur Utama

1. **Kaggle-Only Remote (Tanpa Browser & Tanpa Package `kaggle`):** Kontrol kernel via Kaggle REST API v1 (`username` + `key` atau `kaggle.json`) + heartbeat otomatis 60 detik.
2. **SSE Streaming & Anti-Terpotong:** Foreground Service + *incremental SQLite flush* + **Kaggle Gateway Recall** via `x-request-id`.
3. **Network QR Sync:** Sinkronisasi langsung antar perangkat (`PC ↔ Android` / `HP ↔ HP`) lewat QR Code besar (`>= 240dp`), Ephemeral Token, dan diff SHA-256.
4. **`.AIPack` Backup Terenkripsi:** Ekspor/impor arsip `.aipack` (ZIP) dengan sandi enkripsi **AES-256** opsional yang selalu aktif.
5. **Paritas Penuh & Tipografi Editorial:** Karakter, Persona (`{{user}}`), Private & Group Chat (`@Mention`, Manual Turn, Regenerate & Alternate, Edit/Hapus saat generasi berjalan), Memori Dua Tingkat + Summarize AI, Sampler DRY, 12 Bahasa UI, Accessibility (*Auto-Translate UI* & *Image Provider Switcher*), serta Rich Dev Notifications.
