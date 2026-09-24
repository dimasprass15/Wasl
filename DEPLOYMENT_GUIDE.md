# Panduan Build & Deploy Web PWA Wasl ke Vercel

Dokumen ini berisi panduan lengkap dan perintah langkah demi langkah (*cheatsheet*) untuk melakukan pembaruan kode, build Flutter Web PWA, dan deployment otomatis ke Vercel via GitHub.

---

## 📌 Alur Kerja Singkat (Workflow)

```mermaid
graph TD
    A[Modifikasi Kode Flutter / Bugfix] --> B[Naikkan Versi / Build Number]
    B --> C[Jalankan flutter build web --release]
    C --> D[Git Commit Kode & build/web]
    D --> E[Git Push ke GitHub]
    E --> F[Vercel Otomatis Deploy Hasil Build]
    F --> G[PWA Pengguna Menerima Popup Update]
```

---

## 🚀 Langkah Demi Langkah

### 1. Naikkan Versi / Build Number
Agar sistem deteksi update di PWA mendeteksi adanya pembaruan dan membersihkan cache lama pengguna, perbarui 2 file berikut:

1. **`pubspec.yaml`**:
   ```yaml
   version: 1.0.0+<NOMOR_BUILD_BARU>
   # Contoh: version: 1.0.0+8
   ```

2. **`web/version.json`**:
   ```json
   {
     "app_name": "wasl",
     "version": "1.0.0",
     "build_number": "<NOMOR_BUILD_BARU>",
     "package_name": "wasl"
   }
   ```

---

### 2. Jalankan Build Web (Release Mode)
Jalankan perintah ini di terminal root proyek (`d:\Tahseena\wasl`):

```bash
flutter build web --release
```

> **Catatan:** Perintah ini akan mengompilasi seluruh source code Dart dan aset ke folder `build/web/`.

---

### 3. Git Add, Commit & Push ke GitHub

Setelah proses build selesai, jalankan perintah git berikut:

```bash
# 1. Cek file yang berubah
git status

# 2. Tambahkan semua perubahan (kode sumber + folder build/web)
git add .

# 3. Buat commit dengan pesan yang jelas
git commit -m "chore(release): build web PWA version 1.0.0+8 and update features"

# 4. Push ke repositori GitHub
git push origin main
```
*(Catatan: ganti `main` dengan nama branch aktif Anda jika berbeda, misalnya `master`).*

---

## ⚡ Perintah Cepat Sekali Jalan (One-Liner PowerShell)

Jika Anda ingin menjalankan build dan langsung push secara otomatis dalam satu perintah di PowerShell:

```powershell
flutter build web --release; if ($?) { git add .; git commit -m "chore: update build web PWA"; git push }
```

---

## 🔍 Mengapa `build/web` Harus Masuk ke Git?

* Proyek Wasl dikonfigurasi di `vercel.json` dengan:
  ```json
  "outputDirectory": "build/web"
  ```
* Di `.gitignore`, folder `build/web/` dibuka khusus (`!build/web/`) agar hasil build terunggah ke repo GitHub.
* Ketika Anda melakukan `git push`, Vercel secara instan menyajikan file-file static HTML, JS (CanvasKit/WASM), dan service worker dari `build/web/` tanpa perlu menjalankan compiler Flutter di cloud Vercel (hemat waktu build dan 100% konsisten).

---

## 📱 Siklus Auto-Update di Sisi Pengguna (PWA)

1. Ketika user membuka web/PWA, `AppUpdateService` akan mencocokkan versi lokal dengan `version.json` di server.
2. Jika ada build number baru, popup update elegan akan muncul.
3. Saat tombol update ditekan, cache service worker di-refresh dan halaman dimuat ulang dengan versi terbaru.
