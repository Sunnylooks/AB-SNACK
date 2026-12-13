# Rancangan database AB SNACK

Dokumen ini menggambarkan rancangan data untuk pencatatan stok berdasarkan [kebutuhan dan alur aplikasi](kebutuhan-dan-alur.md). Diagram berikut berfokus pada barang dan transaksi.

## Diagram hubungan entitas

```mermaid
erDiagram
    PRODUCTS ||--o{ MOVEMENTS : memiliki
    PRODUCTS {
        INTEGER id PK
        TEXT branch
        TEXT category
        INTEGER min_stock
        TEXT name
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
| `branch` | TEXT | Wajib | Cabang pemilik barang. Transaksi dan modal mengikuti cabang melalui ID barang. |
| `name` | TEXT | Wajib, unik per cabang | Nama barang. Pencocokan unik menggunakan `NOCASE` SQLite. |
| `category` | TEXT | Opsional, maksimal 40 karakter | Kategori barang. Pilihan diambil dari barang cabang aktif. |
| `min_stock` | INTEGER | 0 sampai 1.000.000.000 | Peringatan di beranda dan daftar barang ketika stok ≤ batas. Nilai awal 0 hanya memperingatkan stok habis. |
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
- Setelah modal awal ditetapkan, server memeriksa saldo transaksi menurut urutan tanggal dan ID.
- `UNIQUE(branch, name)` membuat nama barang bisa sama di dua cabang dengan stok dan HPP yang berbeda.
- `users.branch` membatasi staff ke satu cabang. Owner dapat memilih salah satu cabang untuk melihat atau mencatat stok.

## Pengemasan, kasir dan dokumen stok

`products.is_raw` menandai bahan yang disimpan dalam gram. `weight_g` menyimpan berat per kemasan dan `sell_price` harga jual standar. Nilai total rupiah di `cost_baselines.total_cost` dan `movements.total_cost` mempertahankan modal pembelian yang tidak bulat per gram. Baris lama menggunakan biaya per satuan.

`documents` menyimpan cabang asal, tujuan transfer, nomor unik, ID permintaan, jenis, status, tanggal, petugas, nominal dan HPP. Rincian JSON menyimpan salinan nama, kuantitas, harga dan referensi nota. `movements.doc_id` menghubungkan perubahan stok dengan dokumen. Satu transaksi SQLite mencakup semua baris agar kegagalan satu barang membatalkan keseluruhan dokumen.

API memakai `GET /documents`, `POST /documents`, serta `POST /documents/{id}/receive` atau `/cancel`. Gunakan header cabang dan token yang sama dengan API barang.
