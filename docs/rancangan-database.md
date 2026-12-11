# Rancangan database AB SNACK

Dokumen ini menggambarkan rancangan data untuk pencatatan stok berdasarkan [kebutuhan dan alur aplikasi](kebutuhan-dan-alur.md). Struktur ini mengikuti kode backend yang sudah ada di folder kerja; kode tersebut akan dimasukkan pada tahap commit backend.

## Diagram hubungan entitas

```mermaid
erDiagram
    PRODUCTS ||--o{ MOVEMENTS : memiliki
    PRODUCTS {
        INTEGER id PK
        TEXT name UK
        TEXT unit
        INTEGER initial_stock
    }
    MOVEMENTS {
        INTEGER id PK
        INTEGER product_id FK
        TEXT kind
        INTEGER quantity
        TEXT date
        TEXT note
    }
```

Satu barang dapat memiliki **nol atau banyak transaksi stok**. Setiap transaksi mengacu tepat pada satu barang melalui `product_id`. Barang baru dapat disimpan tanpa transaksi; stok awal dicatat pada data barang.

## Entitas dan atribut

### `products` — barang

| Atribut | Tipe SQLite | Ketentuan | Keterangan |
| --- | --- | --- | --- |
| `id` | INTEGER | Primary key | Identitas barang. |
| `name` | TEXT | Wajib, unik | Nama barang. Pencocokan unik menggunakan `NOCASE` SQLite. |
| `unit` | TEXT | Wajib | Satuan pencatatan, misalnya bungkus atau pcs. |
| `initial_stock` | INTEGER | Wajib, minimal 0 | Stok saat barang pertama kali dicatat. |

### `movements` — transaksi stok

| Atribut | Tipe SQLite | Ketentuan | Keterangan |
| --- | --- | --- | --- |
| `id` | INTEGER | Primary key | Identitas transaksi. |
| `product_id` | INTEGER | Wajib, foreign key ke `products.id` | Barang yang masuk atau keluar. |
| `kind` | TEXT | Wajib; `in` atau `out` | Jenis transaksi: masuk atau keluar. |
| `quantity` | INTEGER | Wajib, lebih dari 0 | Jumlah dalam satuan barang. |
| `date` | TEXT | Wajib; format `YYYY-MM-DD` | Tanggal transaksi. |
| `note` | TEXT | Wajib di database; default string kosong | Catatan opsional bagi pengguna. |

## Perhitungan dan aturan

Stok saat ini **tidak disimpan sebagai kolom tersendiri**. Server menghitungnya saat data barang diminta:

```text
stok saat ini = stok awal + total transaksi masuk - total transaksi keluar
```

Contoh: stok awal 20 bungkus, transaksi masuk 10 bungkus, dan transaksi keluar 8 bungkus menghasilkan stok 22 bungkus.

- Penambahan, perubahan, atau penghapusan data yang menghasilkan stok saat ini negatif ditolak dalam transaksi database.
- Barang dengan transaksi terkait tidak dapat dihapus; ini mempertahankan hubungan dengan riwayat.
- Nama dan satuan tidak boleh kosong setelah spasi di awal dan akhir dihapus. Validasi tanggal, nilai, dan teks dilakukan di API; beberapa batasan juga diterapkan pada skema SQLite.
- Pemeriksaan stok menggunakan saldo total yang ada, bukan saldo historis berdasarkan urutan tanggal. Tanggal dapat dipakai untuk menampilkan riwayat, tetapi rancangan ini tidak menjamin saldo pada setiap tanggal di masa lalu selalu nonnegatif.
- Perubahan atau penghapusan transaksi mengubah stok hasil perhitungan; catatan awal barang bukan transaksi masuk dan tidak tampil sebagai transaksi pada riwayat.

## Batasan rancangan

Aplikasi awal tidak memiliki entitas akun, pemasok, pelanggan, atau pengiriman karena kebutuhan tersebut belum menjadi cakupan yang disepakati. Rancangan dan aturan dapat berkembang setelah aplikasi diuji bersama mitra.
