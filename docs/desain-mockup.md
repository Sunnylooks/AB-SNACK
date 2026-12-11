# Mockup dan arah desain AB SNACK

## Referensi dan tujuan

Desain aplikasi mengambil inspirasi dari spanduk AB SNACK yang ditunjukkan dalam diskusi: merah dan kuning sebagai warna utama, serta sedikit ungu tua. Antarmuka ditujukan untuk membantu pengguna melihat stok dan mencatat barang masuk atau keluar dengan cepat.

Tampilan dirancang sederhana dan tetap menarik, dengan tulisan yang mudah dibaca, jarak yang nyaman, dan ikon yang digunakan secukupnya. Warna, bentuk, dan susunan dapat disesuaikan kembali setelah aplikasi dicoba.

## Mockup awal

![Mockup empat layar aplikasi AB SNACK](images/mockup-ab-snack.png)

Gambar ini adalah rancangan visual awal, bukan tangkapan layar aplikasi yang sudah selesai. Nama barang, tanggal, dan angka di dalamnya adalah data contoh. Tulisan AB SNACK pada gambar merupakan interpretasi visual; logo tersebut bukan hasil ekstraksi logo asli dari spanduk.

## Layar yang direncanakan

1. **Beranda:** ringkasan jenis barang, aktivitas stok, serta tombol untuk mencatat barang masuk dan keluar.
2. **Barang:** pencarian, daftar nama barang beserta stok, dan tombol tambah barang. Detail barang menjadi jalan masuk untuk mengubah atau menghapusnya.
3. **Formulir pergerakan stok:** pilihan barang, jumlah, tanggal, dan catatan opsional. Gambar menampilkan contoh barang keluar; formulir barang masuk menggunakan alur yang serupa.
4. **Riwayat:** daftar transaksi dan filter semua, masuk, atau keluar. Pengguna dapat membuka transaksi untuk melihat detail dan memperbaiki kesalahan.

Navigasi utama terdiri dari Beranda, Barang, dan Riwayat. Label tetap ditampilkan bersama ikon agar fungsi menu mudah dikenali.

## Prinsip tampilan

- Gunakan merah untuk tindakan utama dan kuning sebagai aksen yang merujuk pada spanduk, dengan latar terang dan teks yang mudah dibaca.
- Utamakan informasi yang dibutuhkan pengguna: nama barang, jumlah stok, satuan, jenis transaksi, dan tanggal.
- Gunakan formulir singkat, label yang jelas, serta umpan balik setelah pengguna menyimpan atau menghapus data.
- Sediakan tampilan saat memuat, data kosong, kesalahan koneksi, validasi input, dan konfirmasi hapus. Kondisi-kondisi ini belum digambarkan dalam mockup.
- Pastikan tata letak dapat digunakan pada berbagai ukuran layar dan tidak bergantung pada warna saja untuk membedakan barang masuk dan keluar.

## Catatan implementasi

Mockup adalah acuan visual dan dapat berubah. Pada rancangan kebutuhan, ringkasan harian menghitung **jumlah transaksi**, bukan menjumlahkan kuantitas barang dengan satuan berbeda. Tampilan aplikasi yang dibangun dapat berbeda dari gambar selama alur dan kebutuhan tersebut tetap terpenuhi.

Kebutuhan dan alur lengkap tersedia di [kebutuhan-dan-alur.md](kebutuhan-dan-alur.md).
