import 'dart:io';

/// Languages of the interface. Watermarks stay in Indonesian, because they
/// are written for Indonesian recipients.
enum AppLanguage {
  id('Indonesia'),
  en('English');

  const AppLanguage(this.label);
  final String label;
}

/// English on desktops, Indonesian on phones and tablets.
AppLanguage defaultLanguage() => Platform.isAndroid || Platform.isIOS
    ? AppLanguage.id
    : AppLanguage.en;

/// Set before the first screen, and again when the user picks another one.
AppLanguage appLanguage = defaultLanguage();

bool get _english => appLanguage == AppLanguage.en;

String tr(String id, String en) => _english ? en : id;

/// For text that sits in a const enum or map.
String trLabel(String id) => _english ? englishLabels[id] ?? id : id;

/// "1 page", "3 pages".
String plural(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

const englishLabels = {
  'Lindungi':
      'Protect',
  'Alat':
      'Tools',
  'Brankas':
      'Vault',
  'Pengaturan':
      'Settings',
  'Biru':
      'Blue',
  'Merah':
      'Red',
  'Hijau':
      'Green',
  'Abu-abu':
      'Grey',
  'Hitam':
      'Black',
  'Kuning':
      'Yellow',
  'KTP':
      'ID card (KTP)',
  'Kartu Keluarga':
      'Family card (KK)',
  'NPWP':
      'Tax card (NPWP)',
  'SIM':
      'Driving licence (SIM)',
  'Paspor':
      'Passport',
  'Ijazah atau sertifikat':
      'Diploma or certificate',
  'Rekening koran atau slip gaji':
      'Bank statement or payslip',
  'Dokumen lain':
      'Other document',
  'Lamaran pekerjaan':
      'Job application',
  'Pembukaan rekening':
      'Opening a bank account',
  'Pengajuan kredit':
      'Loan application',
  'Sewa rumah atau kendaraan':
      'Home or vehicle rental',
  'Pendaftaran pendidikan':
      'School or university enrolment',
  'Registrasi kartu SIM':
      'SIM card registration',
  'Perjalanan dan akomodasi':
      'Travel and accommodation',
  'Tujuan lain':
      'Other purpose',
  'Atur PDF':
      'Organise PDF',
  'Ubah dari PDF':
      'Convert from PDF',
  'Ubah ke PDF':
      'Convert to PDF',
  'Gabungkan PDF':
      'Merge PDF',
  'Gabungkan':
      'Merge',
  'Menyatukan beberapa PDF sesuai urutan yang Anda atur.':
      'Joins several PDFs in the order you set.',
  'Pisahkan PDF':
      'Split PDF',
  'Pisahkan':
      'Split',
  'Mengambil halaman tertentu, atau memisahkan setiap halaman.':
      'Takes out certain pages, or separates every page.',
  'Kompres':
      'Compress',
  'Mengecilkan PDF atau foto sampai di bawah ukuran yang diminta. Teks pada PDF hasil tidak bisa diseleksi.':
      'Shrinks a PDF or photo to below the size you choose. Text in the resulting PDF cannot be selected.',
  'Edit PDF':
      'Edit PDF',
  'Edit':
      'Edit',
  'Menambahkan teks, coretan, kotak, atau gambar. Halaman yang diedit menjadi gambar; halaman lain tetap seperti aslinya.':
      'Adds text, drawings, boxes or pictures. Edited pages become images; other pages stay as they are.',
  'PDF ke Word':
      'PDF to Word',
  'Ubah ke Word':
      'Convert to Word',
  'Teks menjadi paragraf yang bisa disunting. Tata letak rumit, tabel, dan gambar di dalam halaman teks tidak ikut persis.':
      'Text becomes editable paragraphs. Complex layouts, tables and pictures inside text pages are not reproduced exactly.',
  'PDF ke PowerPoint':
      'PDF to PowerPoint',
  'Ubah ke PowerPoint':
      'Convert to PowerPoint',
  'Setiap halaman menjadi satu slide dengan kotak teks yang bisa disunting. Gambar di dalam halaman teks tidak ikut.':
      'Every page becomes a slide with editable text boxes. Pictures inside text pages are not included.',
  'PDF ke Excel':
      'PDF to Excel',
  'Ubah ke Excel':
      'Convert to Excel',
  'Teks disusun ke baris dan kolom, satu lembar per halaman. Periksa lagi hasilnya jika tabel aslinya rumit.':
      'Text is arranged in rows and columns, one sheet per page. Check the result if the original table is complex.',
  'PDF ke JPG':
      'PDF to JPG',
  'Ubah ke JPG':
      'Convert to JPG',
  'Setiap halaman menjadi satu JPG. Lebih dari satu halaman disimpan dalam satu berkas ZIP.':
      'Every page becomes a JPG. More than one page is saved in a ZIP file.',
  'Word ke PDF':
      'Word to PDF',
  'Teks, daftar, tabel, dan gambar dari DOCX. Kepala halaman, catatan kaki, dan tata letak rumit belum ikut.':
      'Text, lists, tables and pictures from DOCX. Page headers, footnotes and complex layouts are not included yet.',
  'PowerPoint ke PDF':
      'PowerPoint to PDF',
  'Teks, gambar, tabel, dan warna dasar dari PPTX. Grafik, SmartArt, dan animasi belum ikut.':
      'Text, pictures, tables and basic colours from PPTX. Charts, SmartArt and animations are not included yet.',
  'Excel ke PDF':
      'Excel to PDF',
  'Isi sel setiap lembar sebagai tabel. Rumus memakai nilai terakhir yang tersimpan. Grafik belum ikut.':
      'The cells of every sheet as a table. Formulas use their last saved value. Charts are not included yet.',
  'JPG ke PDF':
      'JPG to PDF',
  'Setiap foto menjadi satu halaman, sesuai urutan yang Anda atur.':
      'Every photo becomes a page, in the order you set.',
  'Seret isi untuk memindahkannya. Cubit halaman untuk memperbesar.':
      'Drag an item to move it. Scroll or pinch to zoom.',
  'Teks':
      'Text',
  'Ketuk tempat teks akan ditulis.':
      'Click where the text should go.',
  'Coret':
      'Draw',
  'Gambar bebas dengan jari atau tetikus.':
      'Draw freely with the mouse or a finger.',
  'Kotak':
      'Box',
  'Seret untuk membuat kotak.':
      'Drag to draw a box.',
  'Sorot':
      'Highlight',
  'Seret di atas bagian yang ingin disorot.':
      'Drag over the part to highlight.',
  'Gambar':
      'Picture',
  'Ketuk tempat gambar akan diletakkan.':
      'Click where the picture should go.',
  'Geser':
      'Move',
};
