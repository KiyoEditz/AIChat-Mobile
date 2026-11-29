# Sinkronisasi Jaringan via QR Code (`Network Sync`)

> Kembali ke [Indeks Rencana](README.md) | Sebelumnya: [kaggle-and-streaming.md](kaggle-and-streaming.md)

---

## 1. Konsep & Keamanan Ephemeral QR

Sinkronisasi **PC ↔ Android** maupun **HP ↔ HP** berjalan langsung antar perangkat tanpa server database cloud:

1. **Mode Penerima (Receiver):**
   - Membuka HTTP server lokal sementara pada port acak.
   - Menghasilkan **Ephemeral Security Token** acak 256-bit yang hanya berlaku untuk sesi tersebut (kedaluwarsa otomatis dalam 5 menit).
   - Menampilkan **QR Code berukuran besar (`>= 240dp × 240dp`)** dengan kontras tinggi (latar putih bersih + *quiet zone*) dan menaikkan kecerahan layar sementara agar mudah di-scan.
   - Isi QR (JSON):
     ```json
     {
       "url": "http://192.168.1.15:48321/sync",
       "token": "ephem_9f8a7c...",
       "expiresAt": 1795950000000,
       "deviceName": "PC-Windows"
     }
     ```
   - Setiap request tanpa header `Authorization: Bearer <token>` ditolak (`401 Unauthorized`), sehingga tidak bisa dibuka dengan menebak URL di browser.

2. **Lintas Jaringan (Beda Wi-Fi / Jaringan Seluler):**
   - **PC ↔ HP:** PC dapat mengaktifkan opsi *"Expose via Cloudflare Tunnel"* sementara agar HP di jaringan 4G/5G tetap bisa scan QR dari PC.
   - **HP ↔ HP:** Menggunakan **Tailscale** atau **Relay WebSocket E2EE** sementara—tidak menjalankan binary `cloudflared` di dalam APK Android (menghindari pembatasan eksekusi binary Android 10+ dan pemborosan baterai).

---

## 2. Alur Streaming, Anti-Duplikat & Resumable Transfer

```mermaid
flowchart LR
  Sender["Pengirim (Scan QR)"] -->|"1. Pilih Kategori Data"| Filter["Characters / Personas / Chats / Memory / Avatars"]
  Filter -->|"2. POST /sync/manifest (id, updatedAt, sha256)"| Receiver["Penerima"]
  Receiver -->|"3. Balas daftar ID yang belum ada / hash berbeda"| Sender
  Sender -->|"4. Stream item satu per satu (JSON / Chunked Avatar)"| Receiver
  Receiver -->|"5. Simpan Atomic per Item ke SQLite"| DB["SQLite Lokal"]
```

- **Seleksi Data di Pengirim:** User dapat mencentang kategori mana saja yang ingin dikirim (`Characters`, `Personas`, `Private Chats`, `Group Chats`, `Memory`, `Avatars`); kategori yang tidak dicentang dilewati.
- **Deteksi Duplikat & Diff:** Penerima membandingkan `id`, `updatedAt`, dan hash `sha256` konten. Data yang identik dilewati (*skip*), sedangkan yang lebih baru atau berbeda masuk antrean transfer.
- **Anti-Rusak Saat Putus:** Karena transaksi SQLite dilakukan **per item** (*atomic*), jika koneksi terputus di item ke-45 dari 100, ke-44 item sebelumnya tetap utuh. Pengirim cukup scan ulang / lanjutkan transfer untuk mengirim sisa 55 item berikutnya.
