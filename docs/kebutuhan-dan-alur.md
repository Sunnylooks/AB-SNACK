# Kebutuhan dan alur aplikasi AB SNACK

## 1. Latar belakang

AB SNACK adalah usaha yang menjual makanan ringan. Berdasarkan hasil wawancara yang disampaikan, pencatatan usaha masih dilakukan secara tertulis di buku dan mitra kesulitan menghitung stok. Mitra menyampaikan bahwa masalah yang terjadi berdampak pada pengurangan karyawan dan pendapatan; rincian hubungan sebab dan akibatnya belum diperoleh.

Mitra membutuhkan pencatatan barang masuk dan barang keluar. Mitra sempat menyebut aplikasi seperti Grab sebagai gambaran fitur yang diinginkan; berdasarkan penjelasan lanjutan, kebutuhan yang disepakati untuk aplikasi ini adalah pencatatan stok masuk dan keluar. Koneksi internet bukan kendala menurut mitra.

## 2. Tujuan

Membantu pengguna mencatat pergerakan barang, melihat jumlah stok yang tersedia, dan memeriksa kembali riwayat barang masuk dan keluar.

## 3. Pengguna dan batasan ruang lingkup

Pengguna adalah pihak AB SNACK yang bertugas mengelola pencatatan stok. Identitas serta pembagian tugas pengguna belum dijelaskan dalam hasil wawancara, sehingga aplikasi awal menggunakan satu alur penggunaan tanpa pembagian peran.

Aplikasi berfokus pada data barang dan pergerakan stok. Pemesanan kurir, pelacakan pengantaran, penjualan, dan pencatatan keuangan tidak termasuk cakupan awal. Tidak ada data barang atau jumlah stok asli yang diberikan; data contoh yang digunakan saat pengembangan harus ditandai sebagai data uji.

## 4. Kebutuhan fungsional

| Kode | Kebutuhan |
| --- | --- |
| F01 | Pengguna dapat melihat daftar barang dan stok yang tersedia. |
| F02 | Pengguna dapat menambah barang dengan nama, satuan, dan stok awal. |
| F03 | Pengguna dapat melihat detail, mengubah, dan menghapus data barang sesuai aturan penghapusan. |
| F04 | Pengguna dapat mencari barang berdasarkan nama. |
| F05 | Pengguna dapat mencatat barang masuk dengan memilih barang, jumlah, tanggal, dan catatan opsional. |
| F06 | Pengguna dapat mencatat barang keluar dengan memilih barang, jumlah, tanggal, dan catatan opsional. |
| F07 | Aplikasi memperbarui stok berdasarkan stok awal dan transaksi masuk serta keluar yang tersimpan. |
| F08 | Pengguna dapat melihat riwayat dan detail transaksi, serta mengubah atau menghapus transaksi yang keliru. |
| F09 | Pengguna dapat mencari riwayat berdasarkan nama barang dan memfilter jenis transaksi. |
| F10 | Beranda menampilkan jumlah jenis barang, jumlah transaksi masuk dan keluar hari ini, serta aktivitas terbaru. |
| F11 | Aplikasi menampilkan validasi formulir, konfirmasi penghapusan, dan pemberitahuan hasil tindakan. |
| F12 | Aplikasi menampilkan kondisi memuat, data kosong, dan kesalahan koneksi beserta pilihan mencoba kembali. |

Fitur rinci di atas merupakan rancangan solusi dari kebutuhan stok yang disampaikan dan ketentuan UAS, bukan kutipan langsung dari mitra. Angka pada ringkasan harian menyatakan **jumlah transaksi**, bukan penjumlahan kuantitas barang dengan satuan yang bisa berbeda.

## 5. Aturan stok dan data

1. Stok awal berupa bilangan bulat nol atau lebih; jumlah setiap transaksi harus berupa bilangan bulat lebih dari nol.
2. Stok saat ini dihitung dari stok awal ditambah total barang masuk dan dikurangi total barang keluar.
3. Transaksi baru maupun perubahan atau penghapusan data ditolak jika membuat stok saat ini menjadi negatif.
4. Barang yang memiliki riwayat transaksi tidak dapat dihapus agar riwayat tetap terjaga.
5. Nama barang dan satuan wajib diisi; nama barang tidak boleh sama dengan nama yang sudah ada.
6. Tanggal transaksi wajib diisi, sedangkan catatan bersifat opsional.
7. Perubahan stok dan transaksi harus diproses secara konsisten di sisi server, sehingga kegagalan tidak menyimpan perubahan sebagian.

Aturan tersebut adalah keputusan rancangan untuk menjaga konsistensi data. Perhitungan saat ini memeriksa saldo total, bukan saldo historis berdasarkan urutan tanggal transaksi.

## 6. Kebutuhan nonfungsional dan teknis

- Antarmuka ditujukan untuk perangkat Android, dengan tata letak responsif dan formulir yang mudah dibaca.
- Identitas visual mengambil inspirasi merah dan kuning dari spanduk AB SNACK; elemen dekoratif dan ikon digunakan secukupnya.
- Aplikasi menggunakan Flutter dan Dart, struktur kode modular, model data, validasi formulir, navigasi beberapa halaman, serta state management.
- Data dinamis disimpan dalam database dan diakses melalui REST API menggunakan operasi CRUD dan pemrograman asinkron.
- Aplikasi memerlukan koneksi ke server API. Implementasi server lokal saat ini ditujukan untuk pengembangan dan demonstrasi; penggunaan operasional memerlukan pengamanan dan penempatan server yang sesuai.
- Kebutuhan UAS juga mencakup dokumentasi mitra yang nyata, pengujian black-box, laporan artikel jurnal, riwayat commit bertahap, dan kemampuan menjelaskan serta mengubah kode saat presentasi.

## 7. Alur penggunaan

### 7.1 Memulai dan melihat stok

1. Pengguna membuka aplikasi; aplikasi mengambil data barang dan riwayat dari server.
2. Beranda menampilkan ringkasan dan aktivitas terbaru.
3. Pengguna membuka menu **Barang** untuk melihat daftar stok atau mencari nama barang.
4. Jika data belum tersedia, aplikasi menampilkan keterangan data kosong. Jika koneksi gagal, aplikasi menampilkan pesan dan pilihan mencoba kembali.

### 7.2 Menambah dan mengelola barang

1. Pengguna memilih **Barang**, lalu **Tambah barang**.
2. Pengguna mengisi nama barang, satuan, dan stok awal, kemudian menyimpan.
3. Aplikasi memvalidasi masukan dan mengirimkannya ke server.
4. Jika berhasil, barang muncul pada daftar. Pengguna dapat membuka detail untuk mengubah atau menghapusnya; penghapusan meminta konfirmasi dan mengikuti aturan riwayat.

### 7.3 Mencatat barang masuk atau keluar

1. Pengguna memilih **Barang masuk** atau **Barang keluar** dari beranda.
2. Jika belum ada barang, pengguna perlu menambahkannya terlebih dahulu.
3. Pengguna memilih barang, mengisi jumlah dan tanggal, serta catatan jika diperlukan.
4. Aplikasi memvalidasi isian dan mengirim transaksi ke server.
5. Server menyimpan transaksi jika aturan stok terpenuhi. Aplikasi memperbarui daftar stok dan riwayat, lalu menampilkan pemberitahuan.
6. Jika validasi atau koneksi gagal, aplikasi menampilkan pesan agar pengguna dapat memperbaiki atau mencoba kembali.

### 7.4 Memeriksa atau memperbaiki riwayat

1. Pengguna membuka menu **Riwayat**.
2. Pengguna dapat mencari barang atau memilih filter **Semua**, **Masuk**, atau **Keluar**.
3. Pengguna membuka transaksi untuk melihat detail dan memilih ubah atau hapus.
4. Penghapusan memerlukan konfirmasi. Server menolak perubahan jika stok hasil akhirnya negatif.

## 8. Diagram alur utama

```mermaid
flowchart TD
    A[Buka aplikasi] --> B{Terhubung ke server?}
    B -- Tidak --> C[Tampilkan pesan dan coba lagi]
    C --> B
    B -- Ya --> D[Beranda]
    D --> E[Daftar barang]
    E --> F[Tambah atau kelola barang]
    D --> G[Catat barang masuk atau keluar]
    G --> H{Barang tersedia dan data valid?}
    H -- Tidak --> I[Tampilkan arahan atau kesalahan]
    I --> G
    H -- Ya --> J{Stok hasil akhir valid?}
    J -- Tidak --> I
    J -- Ya --> K[Simpan transaksi dan perbarui stok]
    K --> L[Lihat riwayat]
    D --> L
    L --> M[Lihat, ubah, atau hapus transaksi]
```

## 9. Hal yang masih perlu dilengkapi

- Data barang awal, stok, dan satuan yang benar dari AB SNACK jika akan digunakan untuk demonstrasi dengan data nyata.
- Foto dan lembar identifikasi atau kebutuhan mitra yang benar-benar tersedia, serta umpan balik setelah mitra mencoba aplikasi.
- Hasil pengujian pada perangkat Android dan hasil pengujian black-box yang terdokumentasi.
- Artikel jurnal, tautan repositori, dan persiapan live modification sesuai ketentuan UAS.
