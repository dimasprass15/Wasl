import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_service.dart';
import '../../features/talaqqi/models/pdf_session_model.dart';

class PdfStorageService {
  static const String bucketName = 'talaqqi_pdfs';
  static const int maxFileSizeBytes = 25 * 1024 * 1024; // Maksimal 25 MB

  /// Mengunggah file PDF ustadz ke Supabase Storage (sessions/{roomId}/{fileName})
  static Future<SessionPdfItem?> uploadSessionPdf({
    required String roomId,
    required String fileName,
    required Uint8List fileBytes,
  }) async {
    try {
      if (fileBytes.isEmpty) {
        throw Exception('File PDF kosong.');
      }
      if (fileBytes.lengthInBytes > maxFileSizeBytes) {
        throw Exception('Ukuran file PDF melebihi batas maksimal 25 MB.');
      }
      if (!SupabaseService.isInitialized) {
        debugPrint('[PdfStorage] Supabase belum aktif, menggunakan mode lokal.');
        return SessionPdfItem(
          id: 'pdf_${DateTime.now().millisecondsSinceEpoch}',
          fileName: fileName,
          storagePath: 'sessions/$roomId/$fileName',
          publicUrl: '',
          fileSizeBytes: fileBytes.lengthInBytes,
          localBytes: fileBytes,
        );
      }

      final client = SupabaseService.client;
      // Normalisasi nama file agar aman untuk URL Supabase Storage
      final cleanFileName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final uniqueId = DateTime.now().millisecondsSinceEpoch;
      final storagePath = 'sessions/$roomId/${uniqueId}_$cleanFileName';

      // Upload binary bytes
      await client.storage.from(bucketName).uploadBinary(
            storagePath,
            fileBytes,
            fileOptions: const FileOptions(
              contentType: 'application/pdf',
              upsert: true,
            ),
          );

      final publicUrl = client.storage.from(bucketName).getPublicUrl(storagePath);
      debugPrint('[PdfStorage] PDF berhasil diunggah: $storagePath ($publicUrl)');

      return SessionPdfItem(
        id: 'pdf_$uniqueId',
        fileName: fileName,
        storagePath: storagePath,
        publicUrl: publicUrl,
        fileSizeBytes: fileBytes.lengthInBytes,
        localBytes: fileBytes,
      );
    } catch (e) {
      debugPrint('[PdfStorage] Error saat upload PDF: $e');
      // Tetap kembalikan dengan localBytes jika jaringan bermasalah agar ustadz lokal tetap bisa render
      return SessionPdfItem(
        id: 'pdf_${DateTime.now().millisecondsSinceEpoch}',
        fileName: fileName,
        storagePath: 'sessions/$roomId/$fileName',
        publicUrl: '',
        fileSizeBytes: fileBytes.lengthInBytes,
        localBytes: fileBytes,
      );
    }
  }

  /// Menghapus file spesifik berdasarkan path
  static Future<bool> deletePdfByPath(String storagePath) async {
    if (storagePath.isEmpty || !SupabaseService.isInitialized) return false;
    try {
      final client = SupabaseService.client;
      await client.storage.from(bucketName).remove([storagePath]);
      debugPrint('[PdfStorage] Berhasil menghapus PDF: $storagePath');
      return true;
    } catch (e) {
      debugPrint('[PdfStorage] Gagal menghapus PDF ($storagePath): $e');
      return false;
    }
  }

  /// Auto-cleanup: Menghapus seluruh file PDF yang diunggah untuk room ini saat kelas selesai
  static Future<void> cleanupSessionPdfs(String roomId) async {
    if (roomId.isEmpty || !SupabaseService.isInitialized) return;
    try {
      final client = SupabaseService.client;
      final folderPath = 'sessions/$roomId';
      final files = await client.storage.from(bucketName).list(path: folderPath);

      if (files.isNotEmpty) {
        final pathsToRemove = files.map((f) => '$folderPath/${f.name}').toList();
        await client.storage.from(bucketName).remove(pathsToRemove);
        debugPrint('[PdfStorage] Berhasil membersihkan ${pathsToRemove.length} PDF untuk room: $roomId');
      }
    } catch (e) {
      debugPrint('[PdfStorage] Info cleanup PDF room $roomId: $e');
    }
  }
}
