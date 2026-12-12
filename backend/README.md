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

Server ini untuk pengembangan dan demonstrasi pada jaringan tepercaya. API belum dilengkapi autentikasi, HTTPS, atau backup otomatis; siapa pun yang dapat mengakses port server dapat membaca dan mengubah data. Jangan publikasikan API atau gunakan untuk data operasional sebelum pengamanan tersebut disiapkan.
