import 'package:flutter/material.dart';

enum AnnotationToolType {
  pen,
  highlighter,
  eraser,
  laser,
}

enum TalaqqiCanvasMode {
  mushaf,
  whiteboard,
  pdf,
}

/// Titik koordinat ter-normalisasi (0.0 <= nx <= 1.0, 0.0 <= ny <= 1.0)
/// Menjamin posisi coretan 100% presisi dan identik di semua ukuran layar (HP kecil, HP besar, Tablet).
class NormalizedPoint {
  final double nx;
  final double ny;

  const NormalizedPoint({
    required this.nx,
    required this.ny,
  });

  Map<String, dynamic> toJson() => {
        'x': nx,
        'y': ny,
      };

  factory NormalizedPoint.fromJson(Map<String, dynamic> json) {
    return NormalizedPoint(
      nx: (json['x'] as num).toDouble(),
      ny: (json['y'] as num).toDouble(),
    );
  }

  Offset toOffset(Size canvasSize) {
    return Offset(nx * canvasSize.width, ny * canvasSize.height);
  }

  static NormalizedPoint fromOffset(Offset offset, Size canvasSize) {
    final width = canvasSize.width <= 0 ? 1.0 : canvasSize.width;
    final height = canvasSize.height <= 0 ? 1.0 : canvasSize.height;
    return NormalizedPoint(
      nx: (offset.dx / width).clamp(0.0, 1.0),
      ny: (offset.dy / height).clamp(0.0, 1.0),
    );
  }
}

/// Data posisi titik Laser Pointer Real-Time (Ter-normalisasi per-ayat / per-halaman PDF)
class LaserPointerData {
  final double nx;
  final double ny;
  final int? ayahNumber;
  final int? surahNumber;
  final int? pageNumber;
  final String? pdfId;
  final bool isActive;
  final int colorValue;
  final int timestamp;

  const LaserPointerData({
    required this.nx,
    required this.ny,
    this.ayahNumber,
    this.surahNumber,
    this.pageNumber,
    this.pdfId,
    required this.isActive,
    this.colorValue = 0xFFFF2D55,
    required this.timestamp,
  });

  Color get color => Color(colorValue);

  Map<String, dynamic> toJson() => {
        'x': nx,
        'y': ny,
        if (ayahNumber != null) 'a': ayahNumber,
        if (surahNumber != null) 's': surahNumber,
        if (pageNumber != null) 'p': pageNumber,
        if (pdfId != null) 'pdf': pdfId,
        'act': isActive,
        'c': colorValue,
        't': timestamp,
      };

  factory LaserPointerData.fromJson(Map<String, dynamic> json) {
    return LaserPointerData(
      nx: (json['x'] as num).toDouble(),
      ny: (json['y'] as num).toDouble(),
      ayahNumber: json['a'] != null ? int.tryParse(json['a'].toString()) : null,
      surahNumber: json['s'] != null ? int.tryParse(json['s'].toString()) : null,
      pageNumber: json['p'] != null ? int.tryParse(json['p'].toString()) : null,
      pdfId: json['pdf'] as String?,
      isActive: json['act'] == true,
      colorValue: json['c'] as int? ?? 0xFFFF2D55,
      timestamp: json['t'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  LaserPointerData copyWith({
    double? nx,
    double? ny,
    int? ayahNumber,
    int? surahNumber,
    int? pageNumber,
    String? pdfId,
    bool? isActive,
    int? colorValue,
    int? timestamp,
  }) {
    return LaserPointerData(
      nx: nx ?? this.nx,
      ny: ny ?? this.ny,
      ayahNumber: ayahNumber ?? this.ayahNumber,
      surahNumber: surahNumber ?? this.surahNumber,
      pageNumber: pageNumber ?? this.pageNumber,
      pdfId: pdfId ?? this.pdfId,
      isActive: isActive ?? this.isActive,
      colorValue: colorValue ?? this.colorValue,
      timestamp: timestamp ?? this.timestamp,
    );
  }
}

/// Garis coretan yang terdiri dari daftar titik ter-normalisasi
class DrawingStroke {
  final String id;
  final List<NormalizedPoint> points;
  final int colorValue;
  final double strokeWidth;
  final AnnotationToolType toolType;
  final int? ayahNumber;
  final int? surahNumber;
  final int? pageNumber;
  final String? pdfId;

  const DrawingStroke({
    required this.id,
    required this.points,
    required this.colorValue,
    required this.strokeWidth,
    required this.toolType,
    this.ayahNumber,
    this.surahNumber,
    this.pageNumber,
    this.pdfId,
  });

  bool get isHighlighter => toolType == AnnotationToolType.highlighter;
  bool get isEraser => toolType == AnnotationToolType.eraser;
  bool get isLaser => toolType == AnnotationToolType.laser;

  Color get color => Color(colorValue);

  Map<String, dynamic> toJson() => {
        'id': id,
        'pts': points.map((p) => p.toJson()).toList(),
        'c': colorValue,
        'w': strokeWidth,
        't': toolType.name,
        if (ayahNumber != null) 'a': ayahNumber,
        if (surahNumber != null) 's': surahNumber,
        if (pageNumber != null) 'p': pageNumber,
        if (pdfId != null) 'pdf': pdfId,
      };

  factory DrawingStroke.fromJson(Map<String, dynamic> json) {
    final ptsList = (json['pts'] as List<dynamic>?)
            ?.map((p) => NormalizedPoint.fromJson(Map<String, dynamic>.from(p)))
            .toList() ??
        [];

    AnnotationToolType tool = AnnotationToolType.pen;
    if (json['t'] == 'highlighter') {
      tool = AnnotationToolType.highlighter;
    } else if (json['t'] == 'eraser') {
      tool = AnnotationToolType.eraser;
    } else if (json['t'] == 'laser') {
      tool = AnnotationToolType.laser;
    }

    return DrawingStroke(
      id: json['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
      points: ptsList,
      colorValue: json['c'] as int? ?? Colors.amber.toARGB32(),
      strokeWidth: (json['w'] as num?)?.toDouble() ?? 4.0,
      toolType: tool,
      ayahNumber: json['a'] != null ? int.tryParse(json['a'].toString()) : null,
      surahNumber: json['s'] != null ? int.tryParse(json['s'].toString()) : null,
      pageNumber: json['p'] != null ? int.tryParse(json['p'].toString()) : null,
      pdfId: json['pdf'] as String?,
    );
  }

  DrawingStroke copyWith({
    String? id,
    List<NormalizedPoint>? points,
    int? colorValue,
    double? strokeWidth,
    AnnotationToolType? toolType,
    int? ayahNumber,
    int? surahNumber,
    int? pageNumber,
    String? pdfId,
  }) {
    return DrawingStroke(
      id: id ?? this.id,
      points: points ?? this.points,
      colorValue: colorValue ?? this.colorValue,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      toolType: toolType ?? this.toolType,
      ayahNumber: ayahNumber ?? this.ayahNumber,
      surahNumber: surahNumber ?? this.surahNumber,
      pageNumber: pageNumber ?? this.pageNumber,
      pdfId: pdfId ?? this.pdfId,
    );
  }
}
