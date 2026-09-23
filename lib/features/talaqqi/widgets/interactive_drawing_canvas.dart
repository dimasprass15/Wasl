import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/annotation_model.dart';

class CanvasRepaintNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Kanvas Gambar Interaktif & Multi-Device Precision Painter
/// Mengonversi titik sentuh menjadi koordinat ter-normalisasi (0.0 - 1.0)
/// dan merender goresan serta laser pointer secara konsisten di semua ukuran layar.
///
/// [referenceSize] — Ukuran referensi untuk normalisasi koordinat lintas device.
/// Jika null, normalisasi menggunakan ukuran kanvas aktual (default, untuk Mushaf & Whiteboard).
/// Untuk mode PDF, referenceSize = ukuran halaman PDF terscale agar koordinat
/// relatif terhadap halaman, BUKAN viewport — sehingga presisi lintas HP ↔ Laptop konsisten.
class InteractiveDrawingCanvas extends StatefulWidget {
  final List<DrawingStroke> strokes;
  final DrawingStroke? currentStroke;
  final LaserPointerData? laserData;
  final bool isInteractive;
  final AnnotationToolType currentTool;
  final Color selectedColor;
  final double strokeWidth;
  final bool isVisible;
  final Size? referenceSize;
  final int? ayahNumber;
  final int? surahNumber;
  final int? pageNumber;
  final String? pdfId;
  final ValueChanged<DrawingStroke>? onStrokeStart;
  final ValueChanged<DrawingStroke>? onStrokeUpdate;
  final ValueChanged<DrawingStroke>? onStrokeEnd;
  final ValueChanged<String>? onStrokeErased;
  final ValueChanged<LaserPointerData>? onLaserPointerMoved;
  final VoidCallback? onLaserPointerEnded;

  const InteractiveDrawingCanvas({
    super.key,
    required this.strokes,
    this.currentStroke,
    this.laserData,
    this.isInteractive = true,
    this.isVisible = true,
    this.currentTool = AnnotationToolType.pen,
    this.selectedColor = const Color(0xFFF59E0B),
    this.strokeWidth = 3.5,
    this.referenceSize,
    this.ayahNumber,
    this.surahNumber,
    this.pageNumber,
    this.pdfId,
    this.onStrokeStart,
    this.onStrokeUpdate,
    this.onStrokeEnd,
    this.onStrokeErased,
    this.onLaserPointerMoved,
    this.onLaserPointerEnded,
  });

  @override
  State<InteractiveDrawingCanvas> createState() => _InteractiveDrawingCanvasState();
}

class _InteractiveDrawingCanvasState extends State<InteractiveDrawingCanvas> {
  DrawingStroke? _localCurrentStroke;
  LaserPointerData? _localLaserData;
  late final CanvasRepaintNotifier _localRepaintNotifier;
  int _lastThrottledBroadcastTime = 0;

  @override
  void initState() {
    super.initState();
    _localRepaintNotifier = CanvasRepaintNotifier();
  }

  @override
  void didUpdateWidget(covariant InteractiveDrawingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.strokes != oldWidget.strokes ||
        widget.currentStroke != oldWidget.currentStroke ||
        widget.laserData != oldWidget.laserData ||
        widget.referenceSize != oldWidget.referenceSize ||
        widget.isVisible != oldWidget.isVisible) {
      _localRepaintNotifier.notify();
    }
  }

  @override
  void dispose() {
    _localRepaintNotifier.dispose();
    super.dispose();
  }

  void _handlePanStart(DragStartDetails details, Size size) {
    if (!widget.isInteractive || size.width <= 0 || size.height <= 0) return;

    final effectiveSize = widget.referenceSize ?? size;
    final normPoint = NormalizedPoint.fromOffset(details.localPosition, effectiveSize);

    if (widget.currentTool == AnnotationToolType.eraser) {
      _checkAndErase(normPoint, size);
      return;
    }

    if (widget.currentTool == AnnotationToolType.laser) {
      final laser = LaserPointerData(
        nx: normPoint.nx,
        ny: normPoint.ny,
        ayahNumber: widget.ayahNumber,
        surahNumber: widget.surahNumber,
        pageNumber: widget.pageNumber,
        pdfId: widget.pdfId,
        isActive: true,
        colorValue: widget.selectedColor.toARGB32(),
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      _localLaserData = laser;
      _localRepaintNotifier.notify();
      widget.onLaserPointerMoved?.call(laser);
      return;
    }

    final double effectiveWidth = widget.currentTool == AnnotationToolType.highlighter
        ? (widget.strokeWidth * 3.5).clamp(14.0, 28.0)
        : widget.strokeWidth;

    final newStroke = DrawingStroke(
      id: 'stroke_${DateTime.now().millisecondsSinceEpoch}_${math.Random().nextInt(9999)}',
      points: [normPoint],
      colorValue: widget.selectedColor.toARGB32(),
      strokeWidth: effectiveWidth,
      toolType: widget.currentTool,
      ayahNumber: widget.ayahNumber,
      surahNumber: widget.surahNumber,
      pageNumber: widget.pageNumber,
      pdfId: widget.pdfId,
    );

    _localCurrentStroke = newStroke;
    _localRepaintNotifier.notify();
    widget.onStrokeStart?.call(newStroke);
  }

  void _handlePanUpdate(DragUpdateDetails details, Size size) {
    if (!widget.isInteractive || size.width <= 0 || size.height <= 0) return;

    final effectiveSize = widget.referenceSize ?? size;
    final normPoint = NormalizedPoint.fromOffset(details.localPosition, effectiveSize);

    if (widget.currentTool == AnnotationToolType.eraser) {
      _checkAndErase(normPoint, size);
      return;
    }

    if (widget.currentTool == AnnotationToolType.laser) {
      final laser = LaserPointerData(
        nx: normPoint.nx,
        ny: normPoint.ny,
        ayahNumber: widget.ayahNumber,
        surahNumber: widget.surahNumber,
        pageNumber: widget.pageNumber,
        pdfId: widget.pdfId,
        isActive: true,
        colorValue: widget.selectedColor.toARGB32(),
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      _localLaserData = laser;
      _localRepaintNotifier.notify();

      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastThrottledBroadcastTime > 30) {
        _lastThrottledBroadcastTime = now;
        widget.onLaserPointerMoved?.call(laser);
      }
      return;
    }

    if (_localCurrentStroke != null) {
      final lastPoint = _localCurrentStroke!.points.isNotEmpty ? _localCurrentStroke!.points.last : null;
      if (lastPoint != null) {
        final dx = (normPoint.nx - lastPoint.nx) * effectiveSize.width;
        final dy = (normPoint.ny - lastPoint.ny) * effectiveSize.height;
        if ((dx * dx + dy * dy) < 4.0) {
          // Abaikan delta sub-piksel agar super ringan
          return;
        }
      }

      final updatedPoints = List<NormalizedPoint>.from(_localCurrentStroke!.points)..add(normPoint);
      _localCurrentStroke = _localCurrentStroke!.copyWith(points: updatedPoints);

      // Render lokal instan langsung pada layer GPU tanpa rebuild widget
      _localRepaintNotifier.notify();

      // Streaming data ke LiveKit secara ter-throttle (~35ms) agar jaringan & CPU tetap ringan
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastThrottledBroadcastTime > 35) {
        _lastThrottledBroadcastTime = now;
        widget.onStrokeUpdate?.call(_localCurrentStroke!);
      }
    }
  }

  void _handlePanEnd(DragEndDetails details) {
    if (!widget.isInteractive) return;

    if (widget.currentTool == AnnotationToolType.laser) {
      _localLaserData = null;
      _localRepaintNotifier.notify();
      widget.onLaserPointerEnded?.call();
      return;
    }

    if (_localCurrentStroke != null) {
      final finalStroke = _localCurrentStroke!;
      _localCurrentStroke = null;
      _localRepaintNotifier.notify();
      widget.onStrokeEnd?.call(finalStroke);
    }
  }

  void _checkAndErase(NormalizedPoint point, Size size) {
    if (widget.onStrokeErased == null || widget.strokes.isEmpty) return;

    final effectiveSize = widget.referenceSize ?? size;
    const eraseRadiusPx = 22.0;
    final normRadiusX = eraseRadiusPx / effectiveSize.width;
    final normRadiusY = eraseRadiusPx / effectiveSize.height;

    for (final stroke in widget.strokes) {
      for (final p in stroke.points) {
        final dx = (p.nx - point.nx) / normRadiusX;
        final dy = (p.ny - point.ny) / normRadiusY;
        if ((dx * dx + dy * dy) <= 1.0) {
          widget.onStrokeErased?.call(stroke.id);
          return;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isVisible) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final activeStroke = _localCurrentStroke ?? widget.currentStroke;
        final activeLaser = _localLaserData ?? widget.laserData;

        final painter = DrawingCanvasPainter(
          repaint: _localRepaintNotifier,
          strokes: widget.strokes,
          currentStroke: activeStroke,
          laserData: activeLaser,
          referenceSize: widget.referenceSize,
        );

        if (!widget.isInteractive) {
          return IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: painter,
              ),
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => _handlePanStart(d, size),
          onPanUpdate: (d) => _handlePanUpdate(d, size),
          onPanEnd: _handlePanEnd,
          child: RepaintBoundary(
            child: CustomPaint(
              size: size,
              painter: painter,
            ),
          ),
        );
      },
    );
  }
}

/// CustomPainter untuk merender garis Pena, Stabilo Tajwid, dan Virtual Laser Pointer
///
/// [referenceSize] digunakan untuk konversi koordinat normalisasi → piksel.
/// Jika null, gunakan ukuran kanvas aktual. Untuk mode PDF, referenceSize
/// = ukuran halaman PDF terscale sehingga titik ter-normalisasi dirender
/// di posisi yang sama di semua device (HP, Tablet, Laptop).
class DrawingCanvasPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final DrawingStroke? currentStroke;
  final LaserPointerData? laserData;
  final Size? referenceSize;

  DrawingCanvasPainter({
    super.repaint,
    required this.strokes,
    this.currentStroke,
    this.laserData,
    this.referenceSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // effectiveSize = referensi koordinat untuk konversi normalisasi → piksel
    final effectiveSize = referenceSize ?? size;

    // 1. Gambar semua goresan yang sudah tersimpan
    for (final stroke in strokes) {
      _drawStroke(canvas, size, effectiveSize, stroke);
    }

    // 2. Gambar goresan aktif yang sedang ditarik jari
    if (currentStroke != null) {
      _drawStroke(canvas, size, effectiveSize, currentStroke!);
    }

    // 3. Gambar Virtual Laser Pointer Real-Time dengan efek glowing presisi tinggi
    if (laserData != null && laserData!.isActive) {
      _drawLaserPointer(canvas, size, effectiveSize, laserData!);
    }
  }

  void _drawStroke(Canvas canvas, Size canvasSize, Size effectiveSize, DrawingStroke stroke) {
    if (stroke.points.isEmpty) return;

    final isHighlighter = stroke.isHighlighter;
    final baseColor = stroke.color;

    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final scale = (canvasSize.width / 400.0).clamp(0.6, 2.5);
    if (isHighlighter) {
      paint.color = baseColor.withValues(alpha: 0.38);
      paint.strokeWidth = stroke.strokeWidth * scale;
      paint.blendMode = BlendMode.srcOver;
    } else {
      paint.color = baseColor.withValues(alpha: 0.95);
      paint.strokeWidth = stroke.strokeWidth * scale;
    }

    if (stroke.points.length == 1) {
      final point = stroke.points.first.toOffset(effectiveSize);
      canvas.drawCircle(point, paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
      return;
    }

    final path = Path();
    final firstPoint = stroke.points.first.toOffset(effectiveSize);
    path.moveTo(firstPoint.dx, firstPoint.dy);

    for (int i = 1; i < stroke.points.length; i++) {
      final p0 = stroke.points[i - 1].toOffset(effectiveSize);
      final p1 = stroke.points[i].toOffset(effectiveSize);
      final midPoint = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
      path.quadraticBezierTo(p0.dx, p0.dy, midPoint.dx, midPoint.dy);
    }

    final lastPoint = stroke.points.last.toOffset(effectiveSize);
    path.lineTo(lastPoint.dx, lastPoint.dy);

    canvas.drawPath(path, paint);
  }

  void _drawLaserPointer(Canvas canvas, Size canvasSize, Size effectiveSize, LaserPointerData laser) {
    final center = Offset(laser.nx * effectiveSize.width, laser.ny * effectiveSize.height);
    final color = laser.color;

    // 1. Halo Pendar Luar
    final outerGlowPaint = Paint()
      ..color = color.withValues(alpha: 0.20)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawCircle(center, 20.0, outerGlowPaint);

    // 2. Berkas Sorot Menengah
    final midGlowPaint = Paint()
      ..color = color.withValues(alpha: 0.60)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(center, 11.0, midGlowPaint);

    // 3. Cincin Target Presisi Tipis
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.70)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawCircle(center, 13.0, ringPaint);

    // 4. Inti Sorot Laser Padat
    final corePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 5.0, corePaint);

    // 5. Titik Pusat Sangat Terang
    final hotCenterPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 2.2, hotCenterPaint);
  }

  @override
  bool shouldRepaint(covariant DrawingCanvasPainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.currentStroke != currentStroke ||
        oldDelegate.laserData != laserData ||
        oldDelegate.referenceSize != referenceSize;
  }
}
