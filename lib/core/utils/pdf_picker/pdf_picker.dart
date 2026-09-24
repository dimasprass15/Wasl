import 'dart:typed_data';
import 'pdf_picker_stub.dart'
    if (dart.library.html) 'pdf_picker_web.dart';

/// Representasi file PDF yang dipilih oleh pengguna
class PickedPdfFile {
  final String name;
  final int size;
  final Uint8List bytes;

  PickedPdfFile({
    required this.name,
    required this.size,
    required this.bytes,
  });
}

abstract class PdfPickerBase {
  Future<PickedPdfFile?> pickPdf();
}

/// Fungsi universal untuk memilih file PDF di Web, Android, iOS, & Desktop
Future<PickedPdfFile?> pickPdfFile() => getPdfPicker().pickPdf();
