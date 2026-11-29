# Paritas Fitur, Tipografi Bubble, Accessibility & Notifikasi

> Kembali ke [Indeks Rencana](README.md) | Sebelumnya: [network-sync.md](network-sync.md)

---

## 1. Paritas 100% Fitur Web

Seluruh fitur yang sudah berjalan di versi web (`public/` & `server.js`) wajib tersedia penuh di Android dan Desktop:

- **Karakter:** Buat, edit, hapus profil karakter (nama, avatar, system prompt, kepribadian, pesan pembuka).
- **Persona & Makro `{{user}}`:** Multi-persona (nama, avatar, usia, gender, tinggi, berat, atribut tambahan), pilihan persona aktif per karakter/grup (*draft-safe* di modal Memory), dan substitusi makro `{{user}}` *case-insensitive*.
- **Private Chat:** Multi-sesi per karakter, *Regenerate* & geser *Alternate* (swipe/tombol variasi jawaban), serta **Edit & Hapus pesan saat generasi sedang berjalan**.
- **Group Chat Multi-Karakter:** Multi-sesi grup, judul otomatis dari pesan pertama, format perspektif `[NamaPembicara]: Pesan`, routing **`@Mention`** ke karakter tertentu, dan **Manual Turn** (memicu giliran karakter tanpa mengirim prompt user baru).
- **Memori Dua Tingkat:** Memori Privat per karakter, Memori Grup bersama (yang juga memperbarui memori privat tiap karakter), serta tombol **Summarize with AI**.
- **Sampler Parameters 1:1 (`llama-server`):** Pengaturan parameter generasi termasuk **DRY sampling**, `temperature`, `top_p`, `top_k`, `min_p`, `repeat_penalty`, dan `max_tokens`.

---

## 2. Tipografi & Style Teks Bubble (Wajib Dipertahankan)

Mengacu pada `public/styles.css` dan `public/fonts/`, style bubble dirancang agar nyaman dibaca dalam sesi roleplay panjang:

| Elemen | Implementasi di Jetpack Compose (`Android`) & `Flutter` |
|---|---|
| **Font Assets** | Mengemas `Plus Jakarta Sans`, `Literata` (Regular & Italic), dan `JetBrains Mono` dari `public/fonts/`. |
| **Assistant Bubble** | Font **Literata** (`16sp`, `lineHeight ~1.62`, `letterSpacing = 0.003em`), sudut kiri tipis (`3dp`), dan **garis aksen vertikal `2dp`** di sisi kiri. |
| **User Bubble** | Font **Plus Jakarta Sans** (`16sp`, `lineHeight ~1.58`), permukaan lembut dengan border tipis, sudut kanan bawah `4dp`. |
| **Hierarki Dialog vs Aksi** | Parser `AnnotatedString` (Compose) / `TextSpan` (Flutter): `*aksi/narasi*` dirender *italic* dengan warna lembut (~58% opacity), `"dialog"` tegas *upright*, `**tebal**` *SemiBold*, dan `` `kode` `` memakai `JetBrains Mono`. |

---

## 3. Appearance & Menu Baru: `Accessibility`

### A. Appearance
- Mode tema **System / Dark / Light**, *curated palettes* (Obsidian & Verdigris, Slate & Nord Blue, dll.), *custom color picker*, dan ukuran font (`Small / Medium / Large`).
- **Selector 12 Bahasa UI** (`AR, DE, EN, ES, FR, HI, ID, JP, KO, PT, RU, ZH`) menggunakan aset terjemahan yang sudah ada (`public/Lang/*.json`).

### B. Menu `Settings → Accessibility`
Fitur aksesibilitas tidak aktif secara paksa secara default, melainkan dapat diatur user dari menu ini:
1. **Auto-Translate UI (Berbasis Package):**
   - Yang diterjemahkan adalah **antarmuka (UI)** secara otomatis menggunakan package bahasa yang sudah ada / **Google ML Kit On-Device Translation** (gratis & offline di Android), sehingga label UI tidak perlu diisi manual satu per satu jika user memilih bahasa baru.
2. **Image & Avatar Provider Switcher:**
   - **Default Provider:** **Pinterest** (fetch langsung dari client tanpa backend PC).
   - **Fallback Providers:** Jika Pinterest mengalami kendala/blokir, user dapat mengganti provider di menu *Accessibility* ke sumber media publik berkualitas lain (misal **Wikimedia Commons** atau **Safebooru/Waifu.pics**), di samping pilihan upload galeri lokal dan paste URL.

---

## 4. Sistem Notifikasi Custom (Rich Dev Inbox)

Menggunakan file JSON ringan (`notifications.json` di GitHub Raw) yang diperiksa secara berkala oleh `WorkManager` / saat app dibuka:
- **Bukan Plain Text:** Setiap notifikasi dirender sebagai **Rich Card** kustom dengan badge kategori (`CHANGELOG`, `DEV MESSAGE`, `SECURITY`), warna aksen, pemformatan teks, tanggal, dan tombol aksi opsional (misal membuka tab rilis atau menu terkait).
- Status terbaca disimpan di tabel `read_notifications` SQLite.
