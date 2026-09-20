# Rencana & Spesifikasi: Kapasitas Server VPS LiveKit & Fitur Monitoring Admin Dashboard Wasl

Dokumen ini mencatat spesifikasi infrastruktur server VPS, perhitungan kapasitas kuota kelas serentak, serta desain fitur **Monitoring Server VPS & LiveKit** untuk **Admin Wasl (Super Admin Platform)**.

---

## 1. Spesifikasi Paket VPS & Analisis Kapasitas

### 📌 Data Spesifikasi VPS
- **Biaya**: Rp 87.000 / bulan (Rp 120 / jam)
- **CPU**: 2 vCPU
- **RAM**: 2 GB RAM
- **Storage**: 20 GB Disk SSD
- **Bandwidth**: Unmetered (Port 100 Mbps / 1 Gbps)
- **Engine**: LiveKit SFU (*Selective Forwarding Unit*)

### 🎯 Kebijakan Batasan Kuota Kelas Serentak (*Concurrency Limit*)
- **Batas Aman (*Sweet Spot*)**: **10 s/d 12 Kelas Berjalan Bersamaan dalam 1 Waktu yang Sama (*Concurrent*)**.
- **Kapasitas per Kelas**: Maksimal 11 orang (1 Ustadz + 10 Santri).
- **Karakteristik Kuota Real-Time**:
  - Kuota dihitung hanya pada **detik/jam yang sama saat kelas sedang *Live***.
  - Saat sebuah kelas selesai dan peserta keluar, slot kuota **langsung kosong kembali (0/12)** dan dapat langsung digunakan oleh kelas berikutnya.
- **Kapasitas Operasional Harian (18 Jam/Hari)**:
  - Total sesi per hari: $10 - 12\text{ kelas} \times 18\text{ jam} = \mathbf{180\text{ s/d }216\text{ sesi kelas/hari}}$.
  - Total santri terlayani per hari: **1.800 s/d 2.160 santri setiap hari**.
- **Headroom Performa**:
  - Utilisasi CPU terjaga di **50% – 65%**.
  - Sisa 35% CPU berfungsi sebagai *safety buffer* untuk mencegah delay tajwid, jitter audio, atau lag saat coretan/laser pointer bergerak.
  - Penggunaan RAM stabil di kisaran **~800 MB s/d 1.1 GB** (bebas risiko *Out of Memory*).

---

## 2. Desain Fitur: Monitoring Server & LiveKit pada Admin Dashboard Wasl

> [!IMPORTANT]
> **Hak Akses**: Fitur ini dirancang khusus untuk **Admin Wasl (Super Admin Platform Wasl)** sebagai pemilik dan pengendali utama seluruh ekosistem server dan kelas.

```mermaid
graph TD
    A[VPS LiveKit Server] -->|RoomService API| C[Backend Wasl / Supabase]
    B[Mini Health Agent VPS] -->|CPU / RAM / Bandwidth| C
    C -->|Realtime Stream| D[Admin Dashboard Wasl]
    D -->|Force Close Room / Reset| C
    C -->|DeleteRoom API| A
```

### 📊 A. Widget Kesehatan Server VPS (*Server Health*)
1. **Status Server Indicator**: 
   - 🟢 `Online • Normal` (Load < 75%)
   - 🟡 `Beban Tinggi` (Load 75% - 90%)
   - 🔴 `Offline / Gangguan`
2. **CPU Usage Gauge**: Menampilkan pemakaian CPU realtime (misal: `48% / 2 vCPU`).
3. **RAM Usage Bar**: Menampilkan alokasi memori (misal: `850 MB / 2.0 GB (42%)`).
4. **Bandwidth Real-Time**: Kecepatan trafik keluar & masuk (misal: `TX: 18.2 Mbps • RX: 4.1 Mbps`).
5. **Uptime & Ping Latency**: Durasi server online tanpa restart dan rata-rata latensi koneksi (ms).

---

### 📚 B. Monitoring Kuota Kelas & Peserta Real-Time
1. **Visual Indikator Kuota Kelas Aktif**:
   - Progress bar dinamis: **`8 / 12 Kelas Sedang Berjalan (66%)`**.
   - Peringatan otomatis jika kuota mendekati batas maksimal (12/12).
2. **Total Peserta Belajar Realtime**:
   - Total orang yang sedang berada di room kelas (misal: `68 Orang: 8 Ustadz, 60 Santri`).
3. **Tabel Daftar Kelas Aktif (*Active Rooms Table*)**:
   - **Nama Kelas / Halaqoh**: misal *"Halaqoh Tahsin Pagi - Ustadz Fauzan"*.
   - **Tipe Kelas**: Halaqoh Grup (11 orang) atau Private 1-on-1.
   - **Jumlah Peserta di Dalam**: misal `9 / 11 Santri`.
   - **Durasi Sesi**: Penghitung waktu live (misal: `32 Menit berjalan`).
   - **Kualitas Jaringan Room**: Indikator stabilitas transmisi (*Good / Fair / Poor*).

---

### 🛠️ C. Aksi Kontrol Darurat Admin (*Super Admin Actions*)
1. **Paksa Tutup Sesi Macet (*Force Close / Reset Room*)**:
   - Tombol 1-klik untuk mengakhiri room yang menggantung jika ustadz/santri lupa menutup sesi, sehingga slot kuota langsung dibebaskan.
2. **Inspeksi Peserta (*Inspect Participants*)**:
   - Menampilkan daftar nama santri & ustadz di room tertentu tanpa harus bergabung ke dalam video call.
3. **Tombol *Restart Service LiveKit***:
   - Opsi restart service LiveKit jika dibutuhkan pembersihan cache server.

---

### 📈 D. Statistik & Riwayat Harian
1. **Total Sesi Selesai Hari Ini**: Akumulasi kelas yang berhasil dilaksanakan.
2. **Grafik Jam Sibuk (*Peak Hours*)**: Grafik distribusi penggunaan kelas per jam dalam 18 jam operasional untuk memprediksi jam-jam terpadat.

---

## 3. Arsitektur Teknis Integrasi

1. **LiveKit Server API**:
   - Memanfaatkan REST API resmi LiveKit:
     - `ListRooms` : Mengambil seluruh room yang sedang aktif.
     - `ListParticipants` : Mengambil data peserta di dalam room.
     - `DeleteRoom` : Menutup paksa room dari sisi server.
2. **VPS Metrics Reporter**:
   - Script ringan (*lightweight daemon*) di VPS untuk melaporkan penggunaan CPU/RAM/Bandwidth ke database Supabase setiap 15–30 detik.
3. **Admin Wasl UI (Flutter Web / Mobile Dashboard)**:
   - Widget reaktif dengan `StreamBuilder` atau timer polling 10 detik untuk data LiveKit.

---

---

## 4. Spesifikasi & Arsitektur Kelas Halaqoh (Group Talaqqi: 1 Ustadz + Maks 10 Santri)

> [!IMPORTANT]
> **Prinsip Utama Halaqoh**: Menjaga **adab & ketertiban halaqoh Al-Qur'an**, **kenyamanan antarmuka di layar HP santri**, serta **efisiensi bandwidth VPS LiveKit** yang super hemat.

```mermaid
graph TD
    A[Ustadz - Host / Modurator] -->|1. Pantau Roster Urutan Masuk FIFO| B[Daftar Peserta Halaqoh #1, #2, #3]
    A -->|2. Klik Tombol 'Panggil Baca'| C{Spotlight Active Reciter}
    C -->|Aktifkan Kamera & Mic| D[Santri Terpilih: Mode Setor Tilawah]
    C -->|Tetap Mode Menyimak / Listener| E[Santri Lain: Mode Audio Menyimak]
    A -->|3. Broadcast Mushaf, Anotasi & Laser| F[Kanvas Mushaf / Whiteboard Live Terpadu]
    D -->|Menyimak & Membaca| F
    E -->|Menyimak Serentak| F
```

### 📹 A. Kebijakan Kamera & Tata Letak Layar (*Visual Stage & Camera Policy*)
1. **Sisi Santri (Default Menyimak / *Listener Mode*)**:
   - **Kamera Santri Nonaktif**: Tombol kamera di bilah kontrol bawah **disembunyikan** (hanya tombol Mic & Angkat Tangan).
   - **Layar Penuh Ustadz & Mushaf**: Santri menyimak video Ustadz dan kanvas Al-Qur'an secara jernih tanpa gangguan video banyak murid di layar kecil HP.
2. **Sisi Ustadz**:
   - Kamera Ustadz selalu aktif sebagai *Primary Host*.
   - Ustadz memiliki tombol panel **"Daftar Peserta Halaqoh"** (menampilkan jumlah santri hadir, misal: *8 Santri Hadir*).

---

### ⏱️ B. Sistem Antrean Peserta Otomatis (*First-In, First-Served / FIFO*)
1. **Pencatatan Waktu Masuk (*Join Timestamp*)**:
   - Santri yang bergabung lebih awal otomatis menempati nomor urutan teratas:
     - **#1 Abdullah** (Masuk 16.00) — [📢 Panggil Baca]
     - **#2 Zaid** (Masuk 16.02) — [📢 Panggil Baca]
     - **#3 Farhan** (Masuk 16.05) — [📢 Panggil Baca]
2. **Keadilan & Motivasi**: Santri termotivasi hadir tepat waktu di awal sesi untuk mendapatkan giliran setor tilawah lebih awal.

---

### 🎯 C. Mekanisme Panggilan Tilawah (*Spotlight Active Reciter*)
1. **Aksi Panggilan Ustadz**:
   - Ustadz menekan tombol **"Panggil"** pada nama santri di daftar antrean.
   - Sistem mengirimkan event *Spotlight*: `{ action: 'spotlight_reciter', student_id: '...', student_name: 'Abdullah' }`.
2. **Transisi Tampilan Otomatis (*Split Screen*)**:
   - **Santri Terpilih (*Abdullah*)**:
     - Menerima notifikasi pop-up: *"Giliran Tilawah Anda Dimulai!"*.
     - Kamera & mikrofon Abdullah otomatis aktif.
     - Tampilan layarnya otomatis menjadi **Split View (Ustadz & Dirinya)**.
   - **Layar Ustadz**: Otomatis menampilkan **Split View (Ustadz & Abdullah)** persis seperti mode privat.
   - **Santri Lainnya**: Tetap menyimak dan melihat tayangan Ustadz & Abdullah yang sedang membaca.
3. **Penyelesaian Giliran**:
   - Ustadz menekan tombol **"Selesai Giliran"** atau langsung menekan **"Panggil"** ke santri nomor antrean berikutnya (#2 Zaid).
   - Kamera santri sebelumnya otomatis dinonaktifkan kembali dan beralih ke santri berikutnya secara *seamless*.

---

### 📖 D. Keutuhan Fitur Kanvas di Sisi Ustadz & Murid (100% Sama dengan Mode Privat)
Seluruh fitur visual pembelajaran Al-Qur'an tetap **aktif penuh di sisi Ustadz maupun Murid**:
1. **Kanvas Mushaf Al-Qur'an Digital**: Frame ayat SVG resolusi tinggi, surah navigation, zoom multiplier (0.8x – 1.8x), dan *synchronized auto-scroll*.
2. **Papan Tulis Digital (*Whiteboard Live*)**: Mode penjelasan materi tajwid dan kaidah makharijul huruf.
3. **Virtual Laser Pointer & Coretan Tajwid**: Kilauan laser pointer sub-pixel dan coretan pena/highlighter Ustadz muncul secara *real-time* di seluruh santri.
4. **Izin Tunjuk Santri**: Santri yang sedang mendapat giliran baca dapat menggunakan laser pointer untuk menanyakan waqaf/ayat tertentu ke Ustadz.

---

### 🔇 E. Master Control Ustadz (*Classroom Management*)
1. **Tombol "Mute All Santri"**: Satu klik untuk membungkam semua mikrofon santri penyimak agar suasana kelas tetap hening.
2. **Kunci Interaksi**: Mengunci mode penjelasan materi saat Ustadz sedang memberikan arahan.

---

## Status Rencana
- 📝 **Tersimpan**: Dokumen telah disimpan di artifact `implementation_plan.md` sebagai acuan lengkap untuk implementasi arsitektur **Mode Halaqoh** dan **Monitoring Server VPS LiveKit**.

