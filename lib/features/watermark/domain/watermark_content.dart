import '../../../core/l10n.dart';

const _months = [
  'JANUARI', 'FEBRUARI', 'MARET', 'APRIL', 'MEI', 'JUNI', 'JULI', //
  'AGUSTUS', 'SEPTEMBER', 'OKTOBER', 'NOVEMBER', 'DESEMBER',
];

String formatDateId(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// For the interface; the watermark itself uses capitals.
String formatDateUi(DateTime d) {
  const english = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  if (appLanguage == AppLanguage.en) {
    return '${d.day} ${english[d.month - 1]} ${d.year}';
  }
  final m = _months[d.month - 1];
  return '${d.day} ${m[0]}${m.substring(1).toLowerCase()} ${d.year}';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

enum DocumentType {
  ktp('KTP'),
  kk('Kartu Keluarga'),
  npwp('NPWP'),
  sim('SIM'),
  passport('Paspor'),
  certificate('Ijazah atau sertifikat'),
  bankStatement('Rekening koran atau slip gaji'),
  other('Dokumen lain');

  const DocumentType(this._label);
  final String _label;
  String get label => trLabel(_label);

  /// [saved] is a name, or a label from versions before 0.3.0.
  static String labelOf(String saved) =>
      values.asNameMap()[saved]?.label ?? trLabel(saved);
}

enum Purpose {
  jobApplication('Lamaran pekerjaan', 'LAMARAN PEKERJAAN'),
  bankAccount('Pembukaan rekening', 'PEMBUKAAN REKENING'),
  loan('Pengajuan kredit', 'PENGAJUAN KREDIT'),
  rental('Sewa rumah atau kendaraan', 'KEPERLUAN SEWA'),
  education('Pendaftaran pendidikan', 'PENDAFTARAN PENDIDIKAN'),
  simRegistration('Registrasi kartu SIM', 'REGISTRASI KARTU SIM'),
  travel('Perjalanan dan akomodasi', 'PERJALANAN DAN AKOMODASI'),
  custom('Tujuan lain', '');

  const Purpose(this._label, this.stamp);
  final String _label;
  String get label => trLabel(_label);
  final String stamp;
}

enum ContentProblem { missingPurpose, missingRecipient, expiryBeforeCreation }

/// What the watermark says. Appearance lives in [WatermarkStyle].
class WatermarkContent {
  const WatermarkContent({
    required this.createdOn,
    this.purpose = Purpose.jobApplication,
    this.customPurpose = '',
    this.recipient = '',
    this.validUntil,
    this.forbidOtherUse = true,
  });

  final Purpose purpose;
  final String customPurpose;
  final String recipient;
  final DateTime createdOn;
  final DateTime? validUntil;
  final bool forbidOtherUse;

  String get purposeText => purpose == Purpose.custom
      ? _clean(customPurpose)
      : purpose.stamp;

  List<String> get lines => [
        if (purposeText.isNotEmpty) 'KHUSUS UNTUK $purposeText',
        if (_clean(recipient).isNotEmpty) _clean(recipient),
        'DIBUAT: ${formatDateId(createdOn)}',
        if (validUntil != null) 'BERLAKU HINGGA: ${formatDateId(validUntil!)}',
        if (forbidOtherUse) 'DILARANG DIGUNAKAN UNTUK TUJUAN LAIN',
      ];

  List<ContentProblem> get problems => [
        if (purposeText.isEmpty) ContentProblem.missingPurpose,
        if (_clean(recipient).isEmpty) ContentProblem.missingRecipient,
        if (validUntil != null &&
            dateOnly(validUntil!).isBefore(dateOnly(createdOn)))
          ContentProblem.expiryBeforeCreation,
      ];

  static String _clean(String s) =>
      s.replaceAll(RegExp(r'\s+'), ' ').trim().toUpperCase();

  WatermarkContent copyWith({
    Purpose? purpose,
    String? customPurpose,
    String? recipient,
    DateTime? createdOn,
    DateTime? validUntil,
    bool clearValidUntil = false,
    bool? forbidOtherUse,
  }) =>
      WatermarkContent(
        purpose: purpose ?? this.purpose,
        customPurpose: customPurpose ?? this.customPurpose,
        recipient: recipient ?? this.recipient,
        createdOn: createdOn ?? this.createdOn,
        validUntil: clearValidUntil ? null : validUntil ?? this.validUntil,
        forbidOtherUse: forbidOtherUse ?? this.forbidOtherUse,
      );
}
