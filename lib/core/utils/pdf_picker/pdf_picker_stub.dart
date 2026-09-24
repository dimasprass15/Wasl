import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'pdf_picker.dart';

PdfPickerBase getPdfPicker() => PdfPickerNative();

class PdfPickerNative implements PdfPickerBase {
  @override
  Future<PickedPdfFile?> pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;

    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      final ioFile = File(file.path!);
      if (await ioFile.exists()) {
        bytes = await ioFile.readAsBytes();
      }
    }

    if (bytes == null) return null;

    return PickedPdfFile(
      name: file.name,
      size: file.size,
      bytes: bytes,
    );
  }
}
