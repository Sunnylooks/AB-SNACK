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

Jalankan pemeriksaan setelah memasang dependensi:

```powershell
python -m unittest discover -s backend -p 'test_*.py'
```

## Akun dan hak akses

Aplikasi tidak membuat akun atau password bawaan. Setelah dependensi dipasang, buat owner pertama secara interaktif pada database yang digunakan server:

```powershell
python backend/create_owner.py
```

Masukkan username dan password saat diminta; password tidak ditampilkan di terminal. Username 3-40 karakter (huruf/angka ASCII, titik, garis bawah, strip) dan password minimal 8 karakter. Perintah menolak pembuatan owner pertama lagi bila owner sudah ada. Owner dapat membuat dan menghapus akun staff lewat aplikasi, lalu memberikan password awal secara langsung kepada staff. Fitur ganti atau reset password belum tersedia; owner dapat menghapus dan membuat ulang akun staff jika diperlukan.

Owner dan staff memiliki akses yang sama ke fitur stok. Hanya owner yang dapat melihat, membuat, dan menghapus akun. Data stok memerlukan token login; token berlaku 12 jam dan dapat dicabut dengan logout. Setelah lima kali password salah, login pada akun tersebut ditunda selama lima menit. Aplikasi belum menyimpan sesi setelah ditutup.

### Railway

Perubahan ini belum otomatis diterapkan pada Railway. Saat akan memasang versi baru, pastikan `AB_SNACK_DB=/data/stock.db` menunjuk ke volume yang benar dan buat cadangan database lebih dahulu. Setelah versi baru berjalan, buat owner menggunakan `python create_owner.py` di shell **service Railway yang sedang berjalan**, dengan volume dan variabel yang sama. `railway ssh` membuka shell service; `railway run` berjalan di komputer lokal dan bukan cara membuat akun pada file SQLite di volume Railway. Jangan masukkan password ke source, variabel frontend, atau chat. Sebelum deployment ini, API versi lama masih tidak memiliki autentikasi; setelah pembaruan, aplikasi lama harus diperbarui karena endpoint stok memerlukan login.

Gunakan HTTPS untuk koneksi jarak jauh dan siapkan backup sebelum pemakaian operasional. Endpoint akun belum menyediakan perubahan atau pemulihan password; jangan gunakan akun bersama.
