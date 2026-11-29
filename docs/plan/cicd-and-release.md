# Pipeline CI/CD GitHub Actions & Keamanan Rilis

> Kembali ke [Indeks Rencana](README.md) | Sebelumnya: [database-and-aipack.md](database-and-aipack.md)

---

## 1. Alur Workflow Release (`.github/workflows/release.yml`)

Setiap kali rilis/tag baru dibuat (misal `v1.0.0`), GitHub Actions menjalankan tahapan berikut:

1. **Deteksi Perubahan File (*Change Detection*):**
   - Membandingkan commit antara tag rilis sebelumnya dengan tag saat ini (`git diff --name-only <prev_tag> <curr_tag>`).
   - Jika **tidak ada file yang berubah** pada target build, job build langsung **dibatalkan (*skip*)** dan catatan rilis otomatis diperbarui menjadi:
     > `there is no file updated`
2. **Build Artefak Paralel (Jika Ada Perubahan):**
   - **Android Job (`ubuntu-latest`):** Menjalankan `./gradlew assembleRelease` di `android/`, lalu menandatangani APK menggunakan Release Keystore dari GitHub Secrets.
   - **Desktop Job (`windows-latest`):** Menjalankan `flutter build windows --release` di `desktop/`, lalu mengemas hasil build menjadi arsip `.zip` / installer.
3. **Verifikasi & Publikasi Release:**
   - Menghasilkan file **`SHA256SUMS.txt`** berisi hash SHA-256 dari `.apk`, `.exe` (zip), dan source archive.
   - Mengunggah seluruh artefak (`.apk`, `.exe`, source code, dan `SHA256SUMS.txt`) ke halaman GitHub Release terkait.

---

## 2. Kredensial Gratis di GitHub Secrets

Untuk signing APK rilis secara gratis tanpa layanan berbayar, pemilik repo cukup membuat satu file keystore sendiri menggunakan `keytool` (bawaan Java/Android Studio) setelah kode siap, lalu menyimpannya di **GitHub Repository → Settings → Secrets and variables → Actions**:

| Nama Secret | Isi |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | File `.jks` / `.keystore` yang di-encode ke Base64 |
| `ANDROID_KEYSTORE_PASSWORD` | Password keystore |
| `ANDROID_KEY_ALIAS` | Nama alias key |
| `ANDROID_KEY_PASSWORD` | Password key |

*(Panduan langkah demi langkah membuat keystore dan mengonversinya ke Base64 akan diberikan setelah kode proyek selesai dibuat.)*

---

## 3. Praktik Terbaik Agar APK & `.exe` Bebas *False Positive* Antivirus

- **Android APK:**
  1. Selalu sign dengan **Release Keystore yang konsisten** (tidak menggunakan debug key untuk rilis publik).
  2. Aktifkan **R8 / ProGuard standar** (`isMinifyEnabled = true`) tanpa *obfuscator* komersial agresif atau *packer* yang sering memicu deteksi heuristic antivirus.
  3. Hindari *dynamic code loading* (`DexClassLoader`) dan refleksi tersembunyi.
  4. Gunakan izin (*permissions*) seminimal mungkin: `INTERNET`, `CAMERA` (untuk scan QR), dan `FOREGROUND_SERVICE` (untuk menjaga streaming). Gunakan **Storage Access Framework (SAF)** agar tidak perlu meminta izin `READ_EXTERNAL_STORAGE` penuh.
- **Windows `.exe` (Flutter):**
  - Hindari *packer* seperti UPX, bangun langsung via `windows-latest` GitHub Actions, dan sertakan `SHA256SUMS.txt` agar pengguna dapat memverifikasi keaslian biner.
