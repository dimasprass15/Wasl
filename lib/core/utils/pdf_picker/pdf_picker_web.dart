import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'pdf_picker.dart';

PdfPickerBase getPdfPicker() => PdfPickerWeb();

class PdfPickerWeb implements PdfPickerBase {
  @override
  Future<PickedPdfFile?> pickPdf() async {
    final completer = Completer<PickedPdfFile?>();

    // Dalam mode PWA Standalone (iOS / Android), elemen input TIDAK boleh 'display: none'
    // karena browser security policy akan memblokir dialog pemilihan file.
    // Gunakan position fixed off-screen dengan opacity 0.
    final input = web.document.createElement('input') as web.HTMLInputElement
      ..type = 'file'
      ..accept = '.pdf,application/pdf'
      ..style.position = 'fixed'
      ..style.top = '-9999px'
      ..style.left = '-9999px'
      ..style.opacity = '0'
      ..style.pointerEvents = 'none';

    web.document.body?.append(input);

    StreamSubscription? changeSub;
    StreamSubscription? focusSub;

    void cleanup() {
      changeSub?.cancel();
      focusSub?.cancel();
      input.remove();
    }

    changeSub = web.EventStreamProviders.changeEvent.forTarget(input).listen((event) {
      final files = input.files;
      if (files == null || files.length == 0) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      final file = files.item(0)!;
      final reader = web.FileReader();

      web.EventStreamProviders.loadEndEvent.forTarget(reader).listen((_) {
        try {
          final result = reader.result;
          if (result != null) {
            final jsBuffer = result as JSArrayBuffer;
            completer.complete(PickedPdfFile(
              name: file.name,
              size: file.size,
              bytes: jsBuffer.toDart.asUint8List(),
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

      web.EventStreamProviders.errorEvent.forTarget(reader).listen((_) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
      });

      reader.readAsArrayBuffer(file);
    });

    // Deteksi jika user menutup dialog file tanpa memilih file di browser/PWA
    focusSub = web.EventStreamProviders.focusEvent.forTarget(web.window).listen((_) {
      Future.delayed(const Duration(seconds: 1), () {
        if (!completer.isCompleted && (input.files == null || input.files!.length == 0)) {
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
