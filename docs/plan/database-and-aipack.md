# Skema Database SQLite & Spesifikasi `.AIPack`

> Kembali ke [Indeks Rencana](README.md) | Sebelumnya: [features-and-ui.md](features-and-ui.md)

---

## 1. Skema Database SQLite (`Room` di Android / `sqflite`/`drift` di Desktop)

Menggantikan ratusan file JSON di `data/` agar pembacaan riwayat chat panjang tetap instan, aman dari *race condition*, dan mendukung *incremental flush* saat streaming:

| Tabel | Kolom Utama | Catatan |
|---|---|---|
| `characters` | `id (PK)`, `name`, `avatarPath`, `systemPrompt`, `personality`, `firstMessage`, `sha256`, `updatedAt`, `deletedAt` | Mendukung *soft-delete* & diff sync. |
| `personas` | `id (PK)`, `name`, `avatarPath`, `age`, `gender`, `height`, `weight`, `extraAttributesJson`, `sha256`, `updatedAt`, `deletedAt` | Atribut tambahan disimpan sebagai JSON string. |
| `chat_groups` | `id (PK)`, `name`, `scenario`, `avatarPath`, `memberIdsJson`, `activePersonaId`, `updatedAt`, `deletedAt` | Metadata ruang group chat. |
| `chat_sessions` | `id (PK)`, `type ('private' \| 'group')`, `targetId`, `title`, `createdAt`, `updatedAt`, `deletedAt` | `targetId` merujuk ke `characterId` atau `groupId`. |
| `messages` | `id (PK)`, `sessionId (FK)`, `role`, `speakerId`, `alternatesJson`, `activeAlternateIdx`, `status ('DONE' \| 'STREAMING' \| 'INTERRUPTED')`, `requestId`, `createdAt`, `updatedAt` | `alternatesJson` menyimpan variasi balasan; `requestId` dipakai untuk Kaggle Gateway Recall. |
| `memories` | `id (PK)`, `scope ('private' \| 'group')`, `targetId`, `factsJson`, `eventsJson`, `summary`, `activePersonaId`, `updatedAt` | Menyimpan memori dua tingkat + persona aktif. |
| `read_notifications` | `id (PK)`, `readAt` | Melacak notifikasi dev yang sudah dibaca. |

---

## 2. Spesifikasi Format Arsip `.AIPack`

File `.aipack` adalah arsip **`.zip` standar** yang dibaca/tulis menggunakan **`zip4j`** di Android (dan library ZIP AES di Flutter) agar mendukung **enkripsi sandi opsional yang selalu tersedia (enable)**:

```text
backup_2026-11-29.aipack (ZIP / AES-256 Encrypted)
├── manifest.json        # Versi format, appVersion, exportedAt, scope, daftar checksum
├── characters.json      # Array objek karakter
├── personas.json        # Array objek persona
├── groups.json          # Array ruang grup
├── memories.json        # Memori privat & grup
├── chats/
│   ├── private/         # Sesi & pesan private chat
│   └── groups/          # Sesi & pesan group chat
└── avatars/             # Gambar avatar lokal (.webp / .jpg)
```

### Aturan Keamanan & UX `.AIPack`:
1. **Sandi Opsional (Selalu Enable):** Pada form *Export .AIPack*, kolom sandi selalu aktif dan siap diisi. Jika diisi → arsip dienkripsi dengan **AES-256** (`zip4j`) sehingga isi file tidak dapat dibuka jika file bocor. Jika dikosongkan → diekspor sebagai ZIP standar.
2. **Deteksi Otomatis Saat Import:** Aplikasi otomatis memeriksa `zipFile.isEncrypted`. Jika terkunci, dialog input sandi langsung muncul sebelum ekstraksi dimulai.
3. **Storage Access Framework (SAF):** Android menggunakan `CreateDocument` / `OpenDocument` bawaan OS sehingga tidak membutuhkan izin akses penuh ke penyimpanan HP.
