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

## Cabang

Owner memilih Jl. Prambanan, Borobudur, atau Taman Cibodas di bagian atas aplikasi. Barang, riwayat, modal, dan ringkasan penjualan terpisah per cabang. Staff hanya mengakses cabang penugasannya. Untuk memindahkan staff, buka **Akun → Pilihan akun → Pindah cabang**. Staff harus masuk kembali.

Data lama dan staff lama masuk Jl. Prambanan saat backend baru dijalankan. Cadangkan database dan perbarui aplikasi bersamaan dengan backend. Lihat [petunjuk API](backend/README.md#cabang).

## Alur operasional

- Di Barang, aktifkan **Bahan baku** saat membuat barang curah. Isi berat dalam kg (misalnya 1,5) atau gram dan total modal dalam rupiah. Barang masuk menggunakan total harga pembelian untuk bahan baku. Data lama mempertahankan satuan dan status barang biasa.
- Di Beranda, **Kemas barang** mengurangi curah, mencatat susut terpisah dan menambah satu varian per proses. Gunakan nama unik per bahan dan ukuran, misalnya Koro 100 g atau Koro 1 kg. Nama yang sama dengan berat yang sama menambah stok varian dan memperbarui harga jualnya.
- **Kasir** hanya menampilkan barang nonbahan dengan modal yang telah ditetapkan. Masukkan beberapa barang, pilih di toko atau pengiriman, lalu konfirmasi pembayaran secara manual. Gunakan nota untuk retur. Jangan mencatat ulang penjualan kasir melalui Barang keluar.
- **Nota dan kiriman** menampilkan dokumen cabang. Pengiriman langsung mengurangi stok tersedia. Penjualan dan HPP diakui saat pesanan dinyatakan diterima dan lunas. COD dikonfirmasi saat itu. Jika dibatalkan, pastikan seluruh barang sudah kembali dalam kondisi layak dan dana diselesaikan.
- **Transfer cabang** membawa nilai modal asal. Cabang penerima mengonfirmasi jumlah penuh atau pengembalian penuh. Jika jumlah tidak sesuai, biarkan kiriman terbuka sampai selisih diselesaikan. Pencocokan memakai nama, satuan, jenis dan berat yang sama. Tidak ada omzet transfer.
- **Stok opname** mencatat selisih dan alasan. Retur berdasarkan nota mengurangi penjualan dan HPP pada tanggal retur. Hanya retur layak jual menambah stok. Dokumen dan pergerakan sebelumnya yang sudah dipakai dikunci.
- Setelah koneksi putus, periksa nota sebelum membuat transaksi baru. Alamat dan kontak hanya perlu diisi untuk pengiriman. Pin opsional menggunakan flutter_map dan OpenStreetMap. Akses peta membutuhkan internet.

## Aturan stok

Stok dihitung dari stok awal ditambah transaksi masuk dikurangi transaksi keluar. Perubahan dan penghapusan transaksi yang membuat saldo stok negatif ditolak oleh API dalam transaksi database. Barang yang memiliki riwayat tidak dapat dihapus. Perubahan stok awal juga diperiksa terhadap saldo yang ada.

## Harga dan HPP

Isi modal rata-rata per satuan untuk stok barang lama sebelum mencatat transaksi baru. Stok saat itu menjadi modal awal mulai tanggal pengisian (waktu Jakarta); riwayat sebelumnya tetap disimpan tanpa harga dan tidak dihitung pada ringkasan. Transaksi setelahnya tidak dapat bertanggal sebelum modal awal. Barang baru dengan stok awal perlu harga modal, sedangkan stok awal nol tidak memerlukannya.

Barang masuk mencatat harga beli. Barang keluar dibedakan menjadi penjualan, rusak/kedaluwarsa, dan lainnya; hanya penjualan mencatat harga jual dan dihitung sebagai omzet. HPP memakai rata-rata berjalan berdasarkan urutan tanggal lalu ID transaksi pada tanggal yang sama. Mengubah atau menghapus transaksi menghitung ulang transaksi setelahnya, dan ditolak jika membuat stok negatif dalam urutan tersebut. HPP setiap penjualan dibulatkan ke rupiah terdekat; laba kotor = penjualan - HPP. Ringkasan menampilkan jumlah transaksi lama yang tidak memiliki harga dan tidak menghitung biaya operasional atau kerugian barang rusak.

Setelah modal awal ditetapkan, transaksi lama, satuan, dan stok awal tidak dapat diubah agar nilai modal dan riwayat tetap konsisten. Periksa kembali jumlah stok dan modal sebelum konfirmasi. Pengguna perlu mencatat barang dengan satuan yang konsisten; konversi kg ke gram berlaku hanya untuk bahan baku. Nilai pembelian/penjualan bukan otomatis uang yang telah dibayar/diterima.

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
