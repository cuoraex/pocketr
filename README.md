# PocketR

Aplikasi pencatatan keuangan usaha berbasis Flutter untuk **Windows** dan **Android**. Semua data disimpan secara lokal di perangkat memakai SQLite.

[![App version v1.5.3](https://img.shields.io/badge/App-v1.5.3-2ea44f?style=for-the-badge&logo=github)](https://github.com/cuoraex/pocketr/releases)
[![Downloads](https://img.shields.io/github/downloads/cuoraex/pocketr/total?style=for-the-badge&label=Downloads&cacheSeconds=300)](https://github.com/cuoraex/pocketr/releases/latest)

## Cara Download

1. Buka halaman [Download PocketR Terbaru](https://github.com/cuoraex/pocketr/releases/latest)
2. Pilih file sesuai perangkat:
   - **Windows (PC):** unduh file **`.exe`**, lalu jalankan untuk memasang aplikasi.
   - **Android (HP):** unduh file **`.apk`**, lalu buka untuk memasang (izinkan *instal dari sumber tidak dikenal* jika diminta).

## Donasi

- Tako: <https://tako.id/Cuoraex>

## Fitur Unggulan

- **Offline-first & tanpa langganan** — Semua data tersimpan lokal di SQLite perangkat tanpa perlu server atau internet.
- **Rekap laba bersih & bagi hasil otomatis** — Hitung omzet, HPP, biaya iklan + PPN, operasional, gaji, THR, retur, zakat, sampai pembagian laba pemilik lengkap dengan warna & status **Untung / Rugi**.
- **Impor & ekspor Excel siap pakai** — Tarik data pesanan dari Shopee, TikTok Shop, atau template Excel manual, lengkap dengan impor/template HPP dan ekspor laporan bulanan `.xlsx`.
- **Jalan di Windows & Android** — Satu aplikasi untuk desktop dan HP, dengan tampilan modern serta backup/restore lintas perangkat lewat satu file `.pcktr` yang ringan.
- **Alat bantu terintegrasi** — Pantau stok menipis, plus kalkulator mengambang (logika persen ala kalkulator HP) dan catatan tempel langsung di dalam aplikasi.

## Fitur Utama

- **Ringkasan** — Pantau omzet, laba bersih, total HPP, pengeluaran, target omzet, grafik omzet harian, performa platform (Shopee, Tokopedia, TikTok, Lazada, Manual), produk terjual, pembagian laba pemilik, dan ringkasan tahunan.
- **Penjualan** — Catat transaksi per tanggal, platform, produk, varian, jumlah, nomor pesanan, uang diterima, dan HPP. Mendukung pencarian, filter, dan pagination.
- **Pengeluaran** — Kelola biaya operasional, iklan (termasuk PPN), gaji, THR, retur, dan zakat.
- **Produk, HPP & Stok** — Atur katalog produk dengan thumbnail foto (auto-kompres saat diunggah), warna, ukuran, varian, rincian bahan baku/ongkos, serta stok dan batas peringatan stok menipis.
- **Impor & Ekspor Excel (`.xlsx`)** —
  - Impor penjualan manual, Shopee, dan TikTok Shop.
  - Impor dan unduh template HPP.
  - Ekspor laporan bulanan (ringkasan, penjualan, pengeluaran, produk & HPP).
- **Alat Bantu** — Kalkulator mengambang (bisa diminimize ke pill dan mendukung persen seperti kalkulator HP), catatan tempel, scroll mouse kalender untuk pindah tahun, dan pilihan dropdown urut **A–Z**.
- **Bahasa** — Tersedia dalam **Bahasa Indonesia** dan **English**.

## Screenshot

### Ringkasan

![Ringkasan bulanan PocketR](screenshots/dashboard.png)

### Penjualan

![Halaman penjualan PocketR](screenshots/sales.png)

### Pengeluaran

![Halaman pengeluaran PocketR](screenshots/expenses.png)

### Produk dan HPP

![Halaman produk dan HPP PocketR](screenshots/products.png)

### Tentang

![Halaman informasi aplikasi PocketR](screenshots/about.png)

## Backup & Pemulihan

- Data tersimpan otomatis secara lokal di SQLite.
- Menu **Simpan berkas** dan **Auto-save** (`pocketr-autosave.pcktr`) menyimpan seluruh data keuangan, logo, foto produk (sudah terkompres ringan), dan catatan dalam satu file `.pcktr`.
- Menu **Buka berkas** langsung membuka file manager / File Explorer untuk memulihkan file `.pcktr`, `.db`, atau `.json`.
- Backup JSON lama tetap bisa dibuka dan otomatis dimigrasikan ke SQLite.
