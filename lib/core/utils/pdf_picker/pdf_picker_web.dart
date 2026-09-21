// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';
import 'pdf_picker.dart';

PdfPickerBase getPdfPicker() => PdfPickerWeb();

class PdfPickerWeb implements PdfPickerBase {
  @override
  Future<PickedPdfFile?> pickPdf() async {
    final completer = Completer<PickedPdfFile?>();
    final input = html.FileUploadInputElement()
      ..accept = '.pdf,application/pdf'
      ..style.display = 'none';

    html.document.body?.append(input);

    input.onChange.listen((event) {
      final files = input.files;
      if (files == null || files.isEmpty) {
        input.remove();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      final file = files[0];
      final reader = html.FileReader();

      reader.onLoadEnd.listen((_) {
        try {
          final result = reader.result;
          if (result is Uint8List) {
            completer.complete(PickedPdfFile(
              name: file.name,
              size: file.size,
              bytes: result,
            ));
          } else if (result is ByteBuffer) {
            completer.complete(PickedPdfFile(
              name: file.name,
              size: file.size,
              bytes: Uint8List.view(result),
            ));
          } else if (result is List<int>) {
            completer.complete(PickedPdfFile(
              name: file.name,
              size: file.size,
              bytes: Uint8List.fromList(result),
            ));
          } else {
            completer.complete(null);
          }
        } catch (e) {
          completer.complete(null);
        } finally {
          input.remove();
        }
      });

      reader.onError.listen((_) {
        input.remove();
        if (!completer.isCompleted) completer.complete(null);
      });

      reader.readAsArrayBuffer(file);
    });

    input.click();
    return completer.future;
  }
}
