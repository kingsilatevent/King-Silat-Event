# KING-SILAT-EVENT

## Pembaruan tampilan (gaya aplikasi digital scoring)
- `index.html`: desain baru (latar hitam gradasi, garis emas, panel hitam, kolom nilai kuning dan biru). Semua `id`, `class`, dan `data-*` yang dipakai `app.js` tetap sama.
- `assets/`: tiga gambar contoh tampilan TV skor (`tv-mode3-*.webp`) untuk bagian "Tampilan TV skor". Folder ini harus ikut diunggah ke GitHub.
- `app.js`: hanya dua baris (`enterPortal` dan `leavePortal`) diubah agar semua seksi publik (kelas `public-section`) disembunyikan saat portal dibuka.
- Dihapus: catatan lama "Data kejuaraan di atas masih contoh" dan footer ganda.

## Penyempurnaan alur pendaftaran kontingen
- Tombol Daftar atlet menyimpan kejuaraan yang dipilih sebelum login/registrasi.
- Pengunjung dapat beralih dari Masuk ke Daftar kontingen melalui dialog autentikasi.
- Setelah login berhasil, aplikasi langsung membuka formulir pendaftaran dengan kejuaraan pilihan terisi otomatis.
- Jika verifikasi email diperlukan, pilihan kejuaraan disimpan sementara di browser sampai pengguna login.

## Pengaturan kejuaraan, flyer, juknis, dan kategori
1. Jalankan file `migration_kejuaraan.sql` satu kali di Supabase Dashboard > SQL Editor.
2. Di portal Super Admin/Admin, buka **Kelola kejuaraan** lalu tambah atau edit kejuaraan.
3. Unggah flyer dan juknis (PDF atau gambar untuk flyer), pilih peraturan IPSI atau Tapak Suci, aktifkan nomor pertandingan, kelompok usia, dan isi batas berat kelas A-J/Bebas sesuai juknis resmi panitia.
4. Kontingen akan melihat tautan flyer/juknis dan hanya dapat memilih kategori/kelompok usia/kelas berat yang diaktifkan untuk kejuaraan tersebut.
5. Untuk nomor beregu/ganda/trio, kontingen memilih anggota tim sekaligus. Tapak Suci beregu tangan kosong/bersenjata divalidasi harus campuran putera-puteri; tanding bebas beregu harus satu regu putera atau satu regu puteri.

Catatan: rentang berat badan kelas tidak diisi otomatis karena harus mengikuti juknis resmi masing-masing kejuaraan. Admin wajib mengisinya sebelum membuka pendaftaran.

## Pendaftaran multi-peserta & flyer publik
1. Jalankan `migration_pendaftaran_multi.sql` satu kali di Supabase SQL Editor (setelah `migration_kejuaraan.sql`).
2. Daftarkan peserta: pilih kejuaraan, isi nomor pertandingan, kelompok usia, kelas tanding, dan data atlet per peserta. Klik **+ Tambah peserta** untuk banyak peserta sekaligus, lalu Simpan sekali.
3. Atlet dengan nama + tanggal lahir yang sama dipakai ulang, tidak digandakan.
4. Flyer yang diunggah admin tampil sebagai gambar di kartu kejuaraan untuk semua pengunjung (klik untuk memperbesar).

---

## Halaman & alamat (v2: mengikuti pola platform kejuaraan)

| Alamat | Isi |
|---|---|
| `/` | Beranda: hero, kejuaraan terbaru (maks. 3), cara mendaftar |
| `/kejuaraan` | Semua kejuaraan + filter status |
| `/kejuaraan/<slug>` | Detail satu kejuaraan: flyer, jadwal, lokasi, batas daftar, nomor & usia & kelas berat, tombol Daftar, WhatsApp, Bagikan |
| `/layanan` | Fitur + contoh TV skor |
| `/tentang` | Tentang KING SILAT EVENT |
| `/masuk` | Membuka dialog masuk / daftar kontingen |
| `/portal` | Dashboard kontingen / admin (perlu login) |

`<slug>` dibuat otomatis dari nama kejuaraan (mis. `kejurda-ix-pimda-092-rembang`); nama kembar diberi akhiran `-2`. Tidak perlu mengubah database.

File baru: `router.js` (halaman & alamat), `404.html` (GitHub Pages), `_redirects` (Netlify / Cloudflare Pages), `robots.txt`.
`app.js` dan `index.html` tetap memakai Supabase seperti sebelumnya; alur masuk, pendaftaran atlet, verifikasi, dan portal tidak diubah.

### Hosting
- **GitHub Pages** (`user.github.io/NamaRepo/`): unggah semua file apa adanya. `404.html` memulihkan alamat saat halaman dimuat ulang atau dibagikan.
  Catatan: GitHub Pages membalas alamat dalam (mis. `/kejuaraan/x`) dengan status 404 sebelum dialihkan; tampilan normal, tetapi mesin pencari dan pratinjau tautan kurang ideal.
- **Domain sendiri / Cloudflare Pages / Netlify** (disarankan): file `_redirects` sudah ada, alamat dalam langsung terbuka tanpa pengalihan.

### Pengaturan Supabase yang perlu dicek (Authentication → URL Configuration)
- **Site URL**: alamat situs Anda (mis. `https://username.github.io` atau `https://user.github.io/NamaRepo/`).
- **Redirect URLs**: tambahkan alamat yang sama (boleh dengan `/**`). Tautan verifikasi email diarahkan ke halaman utama situs.

## Pemeriksaan pendaftaran admin & bukti pembayaran
1. Jalankan `migration_pendaftaran_admin.sql` satu kali di Supabase SQL Editor setelah tiga skrip dasar/migrasi di atas. Skrip ini menyiapkan tabel/relasi pembayaran, RPC pengiriman dan verifikasi bukti transfer, serta pengamanan agar kontingen tidak dapat mengubah status atau relasi pembayaran secara langsung.
2. Kontingen mendaftarkan atlet, lalu memilih **Bayar semua tagihan** dan wajib mengunggah bukti transfer (gambar atau PDF, maksimal 8 MB). Bukti disimpan di bucket privat `private-files`.
3. Admin membuka Portal > **Data pendaftar**. Di bagian **Ringkasan per kontingen**, tekan **Periksa detail** untuk melihat profil, setiap data atlet/nomor, foto, berkas atlet, riwayat pembayaran, dan bukti transfer.
4. Admin memeriksa bukti dari bagian **Pembayaran kontingen**, lalu memilih Verifikasi atau Tolak dan menuliskan alasan jika ditolak.
5. Data kejuaraan dimuat dengan pagination internal 1.000 baris per permintaan; tidak ada batas jumlah kejuaraan pada database atau panel admin. Beranda hanya menampilkan tiga kejuaraan sorotan, sedangkan halaman **Kejuaraan** menampilkan daftar lengkap.

## Pembaruan SWO, nomor tim, dan jurus Tapak Suci

Setelah memperbarui file website, jalankan `migration_swo_jurus_tim.sql` satu kali di Supabase SQL Editor. Jalankan setelah `migration_pendaftaran_admin.sql`.

Pada pengaturan setiap kejuaraan, admin dapat menentukan SWO Tim 1 dan SWO Tim 2 dan seterusnya. Kontingen memilih nomor tim ketika mendaftar. SWO dihitung server-side dan ditagihkan satu kali untuk setiap nomor tim pada kejuaraan tersebut; pendaftaran tambahan pada tim yang sudah membayar tidak menagih SWO ulang.

Untuk nomor `Jurus`, admin mengisi delapan nama model jurus (satu nama per baris). Kontingen kemudian memilih model jurus dan jumlah pesilat penampil: 1, 3, atau 5 orang.
