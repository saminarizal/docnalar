import '../../../core/l10n.dart';

enum ToolGroup {
  arrange('Atur PDF'),
  fromPdf('Ubah dari PDF'),
  toPdf('Ubah ke PDF');

  const ToolGroup(this._label);
  final String _label;
  String get label => trLabel(_label);
}

const _images = ['jpg', 'jpeg', 'png', 'webp'];

enum Tool {
  merge(ToolGroup.arrange, 'Gabungkan PDF', 'Gabungkan', ['pdf'],
      'Menyatukan beberapa PDF sesuai urutan yang Anda atur.',
      multiple: true),
  split(ToolGroup.arrange, 'Pisahkan PDF', 'Pisahkan', ['pdf'],
      'Mengambil halaman tertentu, atau memisahkan setiap halaman.'),
  compress(ToolGroup.arrange, 'Kompres', 'Kompres', ['pdf', ..._images],
      'Mengecilkan PDF atau foto sampai di bawah ukuran yang diminta. '
          'Teks pada PDF hasil tidak bisa diseleksi.'),
  edit(ToolGroup.arrange, 'Edit PDF', 'Edit', ['pdf'],
      'Menambahkan teks, coretan, kotak, atau gambar. Halaman yang diedit '
          'menjadi gambar; halaman lain tetap seperti aslinya.'),
  pdfToWord(ToolGroup.fromPdf, 'PDF ke Word', 'Ubah ke Word', ['pdf'],
      'Teks menjadi paragraf yang bisa disunting. Tata letak rumit, tabel, '
          'dan gambar di dalam halaman teks tidak ikut persis.'),
  pdfToPowerPoint(ToolGroup.fromPdf, 'PDF ke PowerPoint', 'Ubah ke PowerPoint',
      ['pdf'],
      'Setiap halaman menjadi satu slide dengan kotak teks yang bisa '
          'disunting. Gambar di dalam halaman teks tidak ikut.'),
  pdfToExcel(ToolGroup.fromPdf, 'PDF ke Excel', 'Ubah ke Excel', ['pdf'],
      'Teks disusun ke baris dan kolom, satu lembar per halaman. Periksa '
          'lagi hasilnya jika tabel aslinya rumit.'),
  pdfToJpg(ToolGroup.fromPdf, 'PDF ke JPG', 'Ubah ke JPG', ['pdf'],
      'Setiap halaman menjadi satu JPG. Lebih dari satu halaman disimpan '
          'dalam satu berkas ZIP.'),
  wordToPdf(ToolGroup.toPdf, 'Word ke PDF', 'Ubah ke PDF', ['docx'],
      'Teks, daftar, tabel, dan gambar dari DOCX. Kepala halaman, catatan '
          'kaki, dan tata letak rumit belum ikut.'),
  powerPointToPdf(ToolGroup.toPdf, 'PowerPoint ke PDF', 'Ubah ke PDF', ['pptx'],
      'Teks, gambar, tabel, dan warna dasar dari PPTX. Grafik, SmartArt, dan '
          'animasi belum ikut.'),
  excelToPdf(ToolGroup.toPdf, 'Excel ke PDF', 'Ubah ke PDF', ['xlsx'],
      'Isi sel setiap lembar sebagai tabel. Rumus memakai nilai terakhir yang '
          'tersimpan. Grafik belum ikut.'),
  jpgToPdf(ToolGroup.toPdf, 'JPG ke PDF', 'Ubah ke PDF', _images,
      'Setiap foto menjadi satu halaman, sesuai urutan yang Anda atur.',
      multiple: true);

  const Tool(this.group, this._label, this._action, this.extensions,
      this._description,
      {this.multiple = false});

  final ToolGroup group;
  final String _label, _action, _description;
  String get label => trLabel(_label);
  String get action => trLabel(_action);
  String get description => trLabel(_description);
  final List<String> extensions;

  /// Takes several files, whose order matters.
  final bool multiple;

  bool get readsPdf => extensions.length == 1 && extensions.first == 'pdf';
}
