# PocketR

Aplikasi pencatatan keuangan usaha berbasis Flutter untuk **Windows** dan **Android**. Semua data disimpan secara lokal di perangkat memakai SQLite.

[![App version v1.5.2](https://img.shields.io/badge/App-v1.5.2-2ea44f?style=for-the-badge&logo=github)](https://github.com/cuoraex/pocketr/releases)
[![Downloads](https://img.shields.io/github/downloads/cuoraex/pocketr/total?style=for-the-badge&label=Downloads&cacheSeconds=300)](https://github.com/cuoraex/pocketr/releases/latest)

## Donasi

- Tako: <https://tako.id/Cuoraex>

## Fitur Utama

- **Ringkasan** — Pantau omzet, laba bersih, total HPP, pengeluaran, target omzet, grafik omzet harian, performa marketplace, produk terjual, pembagian laba pemilik, dan ringkasan tahunan.
- **Penjualan** — Catat transaksi per tanggal, marketplace, produk, varian, jumlah, nomor pesanan, uang diterima, dan HPP. Mendukung pencarian, filter, dan pagination.
- **Pengeluaran** — Kelola biaya operasional, iklan (termasuk PPN), gaji, THR, dan zakat.
- **Produk, HPP & Stok** — Atur katalog produk, foto, warna, ukuran, varian, rincian bahan baku/ongkos, serta stok dan batas peringatan stok menipis.
- **Impor & Ekspor Excel (`.xlsx`)** —
  - Impor penjualan manual, Shopee, dan TikTok Shop.
  - Impor dan unduh template HPP.
  - Ekspor laporan bulanan (ringkasan, penjualan, pengeluaran, produk & HPP).
- **Alat Bantu** — Kalkulator mengambang (bisa diminimize ke pill dan mendukung persen seperti kalkulator HP) serta catatan tempel di dalam aplikasi.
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
- Menu **Buka berkas** langsung membuka file manager / File Explorer untuk membuka file `.pcktr`, `.db`, atau `.json`.
- **Auto-save** di Pengaturan menyimpan cadangan rutin ke `pocketr-autosave.pcktr`.
- **Backup Settings / Restore Settings** di Pengaturan menyimpan dan memulihkan cadangan lengkap beserta foto.
- Backup JSON lama tetap bisa dibuka dan otomatis dimigrasikan ke SQLite.
