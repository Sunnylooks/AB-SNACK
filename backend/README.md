# Backend AB SNACK

REST API menggunakan FastAPI dan SQLite. Dari folder proyek, siapkan lingkungan Python lalu jalankan server:

```powershell
python -m venv backend/.venv
.\backend\.venv\Scripts\Activate.ps1
python -m pip install -r backend/requirements.txt
python backend/server.py
```

Server berjalan pada port `8000` dan membuat `backend/stock.db` saat pertama dijalankan. Lokasi database dan port dapat diubah melalui variabel lingkungan `AB_SNACK_DB` dan `AB_SNACK_PORT`. Database lokal tidak disertakan di Git. Dokumentasi API interaktif tersedia di `http://localhost:8000/docs` saat server berjalan.

Endpoint: `GET /health`, `GET` dan `POST /products`, `PUT` dan `DELETE /products/{id}`, serta `GET` dan `POST /movements`, `PUT` dan `DELETE /movements/{id}`. Daftar produk memuat jumlah `stock` hasil perhitungan. Rincian atribut dan aturan tersedia di [rancangan database](../docs/rancangan-database.md).

`POST /products/{id}/initial-cost` menyimpan modal awal berdasarkan stok saat ini, dengan `expected_stock` agar perubahan stok bersamaan tidak terlewat. `GET /summary?start=YYYY-MM-DD&end=YYYY-MM-DD` menampilkan nilai pembelian, penjualan, HPP, laba kotor, dan jumlah transaksi lama tanpa harga. Siapkan cadangan database sebelum deployment. Lihat aturan HPP dan keterbatasannya di README utama.

Jalankan pemeriksaan setelah memasang dependensi:

```powershell
python -m unittest discover -s backend -p 'test_*.py'
```

## Akun dan hak akses

Aplikasi tidak membuat akun atau password bawaan. Setelah dependensi dipasang, buat owner pertama secara interaktif pada database yang digunakan server:

```powershell
python backend/create_owner.py
```

Masukkan username dan password saat diminta; password tidak ditampilkan di terminal. Username 3-40 karakter (huruf/angka ASCII, titik, garis bawah, strip) dan password minimal 8 karakter. Perintah menolak pembuatan owner pertama lagi bila owner sudah ada. Owner dapat membuat, menghapus, dan mengganti password staff lewat aplikasi, lalu memberikan password baru secara langsung kepada staff. Reset mencabut semua sesi staff.

## Cabang

Kirim header `X-Branch` bernilai `prambanan`, `borobudur`, atau `taman-cibodas` untuk semua endpoint barang, transaksi, dan ringkasan. Login dan `GET /auth/me` mengembalikan `branch`. Owner bebas memilih cabang. Server menolak permintaan staff untuk cabang lain, termasuk akses melalui ID barang atau transaksi.

`POST /users` memerlukan `username`, `password`, dan `branch`. Owner dapat memindahkan staff dengan `PUT /users/{id}/branch` dan badan JSON `{"branch":"borobudur"}`. Sesi staff dicabut dan riwayat tetap pada cabang asal.

Migrasi membangun ulang tabel produk dalam transaksi SQLite agar nama unik per cabang. ID produk lama tetap sama. Produk dan akun lama masuk Jl. Prambanan. Perbarui APK bersama backend karena aplikasi lama tidak mengirim header cabang.

Hanya owner yang dapat mengelola akun. Owner mengganti password sendiri dengan password lama; sesi owner lain dicabut. Data stok memerlukan token login; token berlaku 12 jam dan dicabut dengan logout. Token disimpan di secure storage perangkat dan divalidasi ke server saat aplikasi dibuka. Setelah lima kali password salah, login pada akun tersebut ditunda selama lima menit.

### Railway

Perubahan ini belum otomatis diterapkan pada Railway. Saat akan memasang versi baru, pastikan `AB_SNACK_DB=/data/stock.db` menunjuk ke volume yang benar dan buat cadangan database lebih dahulu. Setelah versi baru berjalan, buat owner menggunakan `python create_owner.py` di shell **service Railway yang sedang berjalan**, dengan volume dan variabel yang sama. `railway ssh` membuka shell service; `railway run` berjalan di komputer lokal dan bukan cara membuat akun pada file SQLite di volume Railway. Jangan masukkan password ke source, variabel frontend, atau chat. Sebelum deployment ini, API versi lama masih tidak memiliki autentikasi; setelah pembaruan, aplikasi lama harus diperbarui karena endpoint stok memerlukan login.

Gunakan HTTPS untuk koneksi jarak jauh dan siapkan backup sebelum pemakaian operasional. Jika owner lupa password, belum ada fitur pemulihan otomatis; jangan gunakan akun bersama.
