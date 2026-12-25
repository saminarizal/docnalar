# DocNalar

**Protect Your Identity. Control Your Documents.**

Aplikasi untuk memberi watermark sesuai tujuan dan menyensor dokumen pribadi
langsung di perangkat. Tanpa akun dan tanpa unggahan.

> Status: 0.1.0, tahap awal. Target pertama Android dan Windows x64.

## Yang ada di versi ini

- Buka PDF (maksimal 200 halaman) atau gambar dari berkas, kamera, atau galeri.
- Watermark berisi tujuan, penerima, tanggal, dan masa berlaku.
- Geser, ubah ukuran, dan putar watermark dengan sentuhan.
- Sensor permanen: hasil ekspor adalah gambar rata tanpa lapisan teks asli.
- Simpan, bagikan, atau masukkan ke brankas AES-256-GCM.
- Tata letak ponsel, tablet, dan desktop; tema terang, gelap, dan sistem.

## Yang belum ada

Pemindai dengan deteksi tepi, OCR luring, PIN dan biometrik, perlindungan
tangkapan layar, cadangan terenkripsi, menu dan pintasan desktop, seret-lepas,
macOS, iOS, Windows ARM64, MSI, AAB, serta materi toko aplikasi.

## Menjalankan

```
flutter create --org id.docnalar --project-name docnalar --platforms=android,windows .
python tool/configure_platforms.py
flutter pub get
dart run build_runner build
flutter run
```

Windows membutuhkan Visual Studio Build Tools dengan komponen C++ ATL.

## Batasan

- Teks pada hasil ekspor tidak bisa diseleksi. Ini konsekuensi sensor permanen.
- Watermark mempersulit penyalahgunaan, tetapi tidak mencegahnya sepenuhnya.
- APK dari CI memakai tanda tangan debug yang bisa berbeda antar-build.
  Memasang build berikutnya dapat mengharuskan aplikasi lama dihapus, dan isi
  brankas ikut hilang. Jangan simpan dokumen penting di brankas versi uji.
- Installer Windows belum ditandatangani, jadi SmartScreen dapat menampilkan
  peringatan.
