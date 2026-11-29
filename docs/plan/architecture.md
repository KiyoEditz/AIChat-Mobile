# Arsitektur Sistem & Struktur Monorepo

> Kembali ke [Indeks Rencana](README.md)

---

## 1. Pilihan Stack Native

- **Android (`android/`): Kotlin + Jetpack Compose**
  - UI deklaratif modern (analoginya seperti React/JSX di web) dengan performa rendering native penuh.
  - Menggunakan **Room (SQLite)** untuk penyimpanan lokal, **OkHttp** untuk jaringan & SSE streaming, **Coroutines/Flow** untuk proses asinkron, dan **EncryptedSharedPreferences (Android Keystore)** untuk menyimpan token sensitif.
- **Desktop Windows (`desktop/`): Flutter (`.exe`)**
  - Mengejar performa native dan kebebasan kustomisasi UI di Windows tanpa overhead browser Chromium (berbeda dari Electron).
  - Menggunakan protokol yang **100% identik** dengan Android untuk `.AIPack`, **Network QR Sync**, dan **Kaggle REST API + Gateway Recall**.

---

## 2. Struktur Monorepo

Mengadopsi pendekatan monorepo modular (mirip struktur terorganisir pada proyek open-source besar seperti Chromium) agar semua komponen berbagi spesifikasi yang sama:

```text
AI-Chat-Mobile/
├── .github/
│   └── workflows/
│       └── release.yml          # Pipeline build & release otomatis (lihat cicd-and-release.md)
├── android/                     # Proyek Gradle Android (Kotlin + Jetpack Compose)
├── desktop/                     # Proyek Flutter Desktop Windows (.exe)
├── kaggle-kernel/               # Gateway Python & metadata untuk kernel Kaggle T4 x2
├── docs/
│   ├── en/ & id/                # Dokumentasi versi web eksisting
│   └── plan/                    # Cetak biru migrasi native (folder ini)
├── scripts/
│   └── settings.html            # Prototype UI konfigurasi mobile sebelum implementasi
└── legacy/                      # Arsip server.js, public/, dan skrip Colab lama
```

---

## 3. Prinsip Privasi (Zero-Server-Dev)

- **Tidak ada database cloud pusat (MongoDB dihapus).**
- **Data hanya berputar pada perangkat user:** Karakter, persona, riwayat chat, memori, dan kredensial Kaggle tidak pernah dikirim ke server pengembang.
- **Peran pengembang terbatas pada:** Pembaruan aplikasi (`.apk` / `.exe`), paket karakter opsional, dan file statis `notifications.json` untuk changelog/pesan dev.

---

## Dokumen Terkait
- Lanjut ke [kaggle-and-streaming.md](kaggle-and-streaming.md) untuk alur inferensi & anti-terpotong.
- Lanjut ke [network-sync.md](network-sync.md) untuk sinkronisasi antar perangkat.
