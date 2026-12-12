# AB SNACK

Aplikasi Flutter untuk mencatat barang dan pergerakan stok. Data contoh pada mockup tidak dimasukkan secara otomatis.

## Menjalankan API lokal

Diperlukan Python 3 dan dependensi FastAPI. Jalankan dari folder proyek:

```powershell
python -m venv backend/.venv
.\backend\.venv\Scripts\Activate.ps1
python -m pip install -r backend/requirements.txt
python backend/server.py
```

Database SQLite dibuat di `backend/stock.db`. Biarkan proses API berjalan. Untuk mengganti lokasi database atau port, atur `AB_SNACK_DB` atau `AB_SNACK_PORT` sebelum menjalankan server.

Versi login ini memerlukan akun owner pertama. Ikuti petunjuk pada `backend/README.md` untuk membuatnya secara interaktif. Server lokal menggunakan HTTP untuk pengembangan; gunakan HTTPS dan siapkan backup sebelum dipakai secara operasional.

## Menjalankan Flutter

```powershell
flutter pub get
flutter run -d chrome --dart-define=API_URL=http://localhost:8000
```

Untuk Android emulator, `flutter run` memakai `http://10.0.2.2:8000` secara default. Untuk perangkat fisik yang berada di jaringan yang sama, ganti alamat dengan IP komputer yang menjalankan server, misalnya:

```powershell
flutter run --dart-define=API_URL=http://192.168.1.10:8000
```

Ganti alamat contoh dengan IP yang sebenarnya dan pastikan firewall mengizinkan koneksi. API lokal harus tetap menyala agar aplikasi berfungsi. HTTP tanpa enkripsi dipakai untuk demo lokal; gunakan HTTPS dan autentikasi sebelum digunakan di lingkungan sebenarnya.

## Aturan stok

Stok dihitung dari stok awal ditambah transaksi masuk dikurangi transaksi keluar. Perubahan dan penghapusan transaksi yang membuat saldo stok negatif ditolak oleh API dalam transaksi database. Barang yang memiliki riwayat tidak dapat dihapus. Perubahan stok awal juga diperiksa terhadap saldo yang ada.

## Pemeriksaan

```powershell
flutter analyze lib test
flutter test
python -m unittest discover -s backend -p 'test_*.py'
```

Uji integrasi layanan Flutter terhadap API nyata menggunakan database uji **kosong dan terpisah**. Buat owner uji di database tersebut, jalankan server, lalu isi variabel lingkungan `AB_TEST_USER` dan `AB_TEST_PASSWORD` secara lokal sebelum menjalankan:

```powershell
flutter test --dart-define=RUN_LIVE_API=true --dart-define=API_URL=http://127.0.0.1:18135 test/live_api_test.dart
```

Sesuaikan URL dengan port server uji. Tes membuat, mengubah, dan menghapus barang serta transaksi dalam database tersebut. Lihat [catatan verifikasi versi awal](docs/pengujian-v1.md).

## Kebutuhan UAS di luar kode

Siapkan bukti wawancara yang sebenarnya, identifikasi kebutuhan, riwayat Git minimal 10 commit yang mencerminkan pekerjaan nyata, hasil uji black-box, umpan balik mitra, artikel jurnal, dan latihan live modification. Tidak ada bukti atau data mitra yang dibuat secara fiktif. Build APK rilis dan pengujian pada perangkat perlu dilakukan di lingkungan Android yang tersedia.
