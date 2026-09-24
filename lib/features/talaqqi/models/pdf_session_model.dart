import 'dart:typed_data';

/// Model untuk item file PDF yang diunggah dalam sesi kelas
class SessionPdfItem {
  final String id;
  final String fileName;
  final String storagePath;
  final String publicUrl;
  final int fileSizeBytes;
  final Uint8List? localBytes;

  const SessionPdfItem({
    required this.id,
    required this.fileName,
    required this.storagePath,
    required this.publicUrl,
    required this.fileSizeBytes,
    this.localBytes,
  });

  String get formattedSize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'file_name': fileName,
        'storage_path': storagePath,
        'public_url': publicUrl,
        'file_size_bytes': fileSizeBytes,
      };

  factory SessionPdfItem.fromJson(Map<String, dynamic> json) {
    return SessionPdfItem(
      id: json['id'] as String? ?? '',
      fileName: json['file_name'] as String? ?? 'Dokumen.pdf',
      storagePath: json['storage_path'] as String? ?? '',
      publicUrl: json['public_url'] as String? ?? '',
      fileSizeBytes: json['file_size_bytes'] as int? ?? 0,
    );
  }

  SessionPdfItem copyWith({
    String? id,
    String? fileName,
    String? storagePath,
    String? publicUrl,
    int? fileSizeBytes,
    Uint8List? localBytes,
  }) {
    return SessionPdfItem(
      id: id ?? this.id,
      fileName: fileName ?? this.fileName,
      storagePath: storagePath ?? this.storagePath,
      publicUrl: publicUrl ?? this.publicUrl,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      localBytes: localBytes ?? this.localBytes,
    );
  }
}

/// State sinkronisasi PDF Real-time antara Ustadz dan Peserta
class PdfSyncState {
  final String? activePdfId;
  final String? activePdfUrl;
  final String? activePdfName;
  final int currentPage;
  final int totalPages;
  final double zoomScale;
  final double scrollRatioX;
  final double scrollRatioY;
  final int timestamp;

  const PdfSyncState({
    this.activePdfId,
    this.activePdfUrl,
    this.activePdfName,
    this.currentPage = 1,
    this.totalPages = 1,
    this.zoomScale = 1.0,
    this.scrollRatioX = 0.0,
    this.scrollRatioY = 0.0,
    int? timestamp,
  }) : timestamp = timestamp ?? 0;

  Map<String, dynamic> toJson() => {
        'id': activePdfId,
        'url': activePdfUrl,
        'name': activePdfName,
        'page': currentPage,
        'total': totalPages,
        'zoom': zoomScale,
        'sx': scrollRatioX,
        'sy': scrollRatioY,
        't': timestamp,
      };

  factory PdfSyncState.fromJson(Map<String, dynamic> json) {
    return PdfSyncState(
      activePdfId: json['id'] as String?,
      activePdfUrl: json['url'] as String?,
      activePdfName: json['name'] as String?,
      currentPage: (json['page'] as num?)?.toInt() ?? 1,
      totalPages: (json['total'] as num?)?.toInt() ?? 1,
      zoomScale: (json['zoom'] as num?)?.toDouble() ?? 1.0,
      scrollRatioX: (json['sx'] as num?)?.toDouble() ?? 0.0,
      scrollRatioY: (json['sy'] as num?)?.toDouble() ?? 0.0,
      timestamp: (json['t'] as num?)?.toInt() ?? 0,
    );
  }

  PdfSyncState copyWith({
    String? activePdfId,
    String? activePdfUrl,
    String? activePdfName,
    int? currentPage,
    int? totalPages,
    double? zoomScale,
    double? scrollRatioX,
    double? scrollRatioY,
    int? timestamp,
  }) {
    return PdfSyncState(
      activePdfId: activePdfId ?? this.activePdfId,
      activePdfUrl: activePdfUrl ?? this.activePdfUrl,
      activePdfName: activePdfName ?? this.activePdfName,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      zoomScale: zoomScale ?? this.zoomScale,
      scrollRatioX: scrollRatioX ?? this.scrollRatioX,
      scrollRatioY: scrollRatioY ?? this.scrollRatioY,
      timestamp: timestamp ?? this.timestamp,
    );
  }
}
