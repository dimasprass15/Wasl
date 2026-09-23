// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';
import 'pdf_picker.dart';

PdfPickerBase getPdfPicker() => PdfPickerWeb();

class PdfPickerWeb implements PdfPickerBase {
  @override
  Future<PickedPdfFile?> pickPdf() async {
    final completer = Completer<PickedPdfFile?>();

    // Dalam mode PWA Standalone (iOS / Android), elemen input TIDAK boleh 'display: none'
    // karena browser security policy akan memblokir dialog pemilihan file.
    // Gunakan position fixed off-screen dengan opacity 0.
    final input = html.FileUploadInputElement()
      ..accept = '.pdf,application/pdf'
      ..style.position = 'fixed'
      ..style.top = '-9999px'
      ..style.left = '-9999px'
      ..style.opacity = '0'
      ..style.pointerEvents = 'none';

    html.document.body?.append(input);

    StreamSubscription? changeSub;
    StreamSubscription? focusSub;

    void cleanup() {
      changeSub?.cancel();
      focusSub?.cancel();
      input.remove();
    }

    changeSub = input.onChange.listen((event) {
      final files = input.files;
      if (files == null || files.isEmpty) {
        cleanup();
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
          cleanup();
        }
      });

      reader.onError.listen((_) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
      });

      reader.readAsArrayBuffer(file);
    });

    // Deteksi jika user menutup dialog file tanpa memilih file di browser/PWA
    focusSub = html.window.onFocus.listen((_) {
      Future.delayed(const Duration(seconds: 1), () {
        if (!completer.isCompleted && (input.files == null || input.files!.isEmpty)) {
          cleanup();
          completer.complete(null);
        }
      });
    });

    // Buka dialog pemilihan file
    try {
      input.click();
    } catch (e) {
      cleanup();
      if (!completer.isCompleted) completer.complete(null);
    }

    return completer.future;
  }
}
