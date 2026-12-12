# Verifikasi versi awal AB SNACK

Versi awal menggabungkan beranda, barang, transaksi masuk/keluar, dan riwayat melalui halaman modular. Backend memakai FastAPI dan SQLite. Pencatatan ini tidak menggantikan pengujian bersama mitra atau pengujian perangkat yang diperlukan untuk tugas.

## Pemeriksaan 12 Desember 2026

- Pengujian layanan Flutter terhadap FastAPI dengan database sementara: tambah dan ubah barang; catat barang masuk dan keluar; ubah dan hapus transaksi; tolak perubahan yang menyebabkan stok negatif; hapus barang setelah transaksi dibersihkan. Hasil: lulus.
- Pengujian widget yang menggunakan API tiruan memeriksa formulir barang, transaksi, beranda, filter dan pengelolaan riwayat. Jalankan `flutter test` untuk memeriksa ulang.
- Aplikasi diluncurkan menggunakan `flutter run -d chrome` dengan API dan database uji. Alat kontrol browser tidak tersedia dan pengujian otomatis Flutter pada platform Chrome berhenti pada pemuatan, sehingga alur visual lengkap di Chrome belum terverifikasi pada pemeriksaan ini.
- Pengujian emulator Android dihentikan atas permintaan pengguna untuk mengurangi beban proses; pengujian Android dan build APK pada versi ini belum selesai.

## Sebelum digunakan oleh mitra

Uji alur lengkap pada perangkat yang akan digunakan, periksa tampilan berbagai ukuran layar, gunakan data sebenarnya dengan persetujuan mitra, dan catat umpan baliknya. Server lokal saat ini belum memiliki autentikasi, HTTPS, atau backup otomatis dan hanya cocok untuk pengembangan dan demonstrasi di jaringan tepercaya.
