import 'package:flutter/material.dart';
import '../models/annotation_model.dart';

/// Kanvas Gambar Interaktif & Multi-Device Precision Painter
/// Mengonversi titik sentuh menjadi koordinat ter-normalisasi (0.0 - 1.0)
/// dan merender goresan serta laser pointer secara konsisten di semua ukuran layar.
class InteractiveDrawingCanvas extends StatelessWidget {
  final List<DrawingStroke> strokes;
  final DrawingStroke? currentStroke;
  final LaserPointerData? laserData;
  final bool isInteractive;
  final AnnotationToolType currentTool;
  final Color selectedColor;
  final double strokeWidth;
  final bool isVisible;
  final int? ayahNumber;
  final int? surahNumber;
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
    this.ayahNumber,
    this.surahNumber,
    this.onStrokeStart,
    this.onStrokeUpdate,
    this.onStrokeEnd,
    this.onStrokeErased,
    this.onLaserPointerMoved,
    this.onLaserPointerEnded,
  });

  void _handlePanStart(DragStartDetails details, BuildContext context, Size size) {
    if (!isInteractive || size.width <= 0 || size.height <= 0) return;
    final normPoint = NormalizedPoint.fromOffset(details.localPosition, size);

    if (currentTool == AnnotationToolType.eraser) {
      _checkAndErase(normPoint, size);
      return;
    }

    if (currentTool == AnnotationToolType.laser) {
      final laser = LaserPointerData(
        nx: normPoint.nx,
        ny: normPoint.ny,
        ayahNumber: ayahNumber,
        surahNumber: surahNumber,
        isActive: true,
        colorValue: selectedColor.toARGB32(),
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      onLaserPointerMoved?.call(laser);
      return;
    }

    final double effectiveWidth = currentTool == AnnotationToolType.highlighter ? (strokeWidth * 3.5).clamp(14.0, 28.0) : strokeWidth;
    final strokeId = 'strk_${DateTime.now().microsecondsSinceEpoch}_${(1000 + (normPoint.nx * 9000).toInt())}';
    final newStroke = DrawingStroke(
      id: strokeId,
      points: [normPoint],
      colorValue: selectedColor.toARGB32(),
      strokeWidth: effectiveWidth,
      toolType: currentTool,
      ayahNumber: ayahNumber,
      surahNumber: surahNumber,
    );
    onStrokeStart?.call(newStroke);
  }

  void _handlePanUpdate(DragUpdateDetails details, BuildContext context, Size size) {
    if (!isInteractive || size.width <= 0 || size.height <= 0) return;
    final normPoint = NormalizedPoint.fromOffset(details.localPosition, size);

    if (currentTool == AnnotationToolType.eraser) {
      _checkAndErase(normPoint, size);
      return;
    }

    if (currentTool == AnnotationToolType.laser) {
      final laser = LaserPointerData(
        nx: normPoint.nx,
        ny: normPoint.ny,
        ayahNumber: ayahNumber,
        surahNumber: surahNumber,
        isActive: true,
        colorValue: selectedColor.toARGB32(),
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      onLaserPointerMoved?.call(laser);
      return;
    }

    if (currentStroke != null) {
      final lastPoint = currentStroke!.points.isNotEmpty ? currentStroke!.points.last : null;
      if (lastPoint != null) {
        final dx = (normPoint.nx - lastPoint.nx) * size.width;
        final dy = (normPoint.ny - lastPoint.ny) * size.height;
        if ((dx * dx + dy * dy) < 4.0) return;
      }
      final updatedPoints = List<NormalizedPoint>.from(currentStroke!.points)..add(normPoint);
      final updatedStroke = currentStroke!.copyWith(points: updatedPoints);
      onStrokeUpdate?.call(updatedStroke);
    }
  }

  void _handlePanEnd(DragEndDetails details) {
    if (!isInteractive) return;
    if (currentTool == AnnotationToolType.laser) {
      onLaserPointerEnded?.call();
      return;
    }
    if (currentStroke != null) onStrokeEnd?.call(currentStroke!);
  }

  void _checkAndErase(NormalizedPoint point, Size size) {
    if (onStrokeErased == null || strokes.isEmpty) return;
    const eraseRadiusPx = 22.0;
    final normRadiusX = eraseRadiusPx / size.width;
    final normRadiusY = eraseRadiusPx / size.height;
    for (final stroke in strokes) {
      for (final p in stroke.points) {
        final dx = (p.nx - point.nx) / normRadiusX;
        final dy = (p.ny - point.ny) / normRadiusY;
        if ((dx * dx + dy * dy) <= 1.0) {
          onStrokeErased?.call(stroke.id);
          return;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (!isVisible) return const SizedBox.shrink();

        final canvasContent = Stack(
          fit: StackFit.expand,
          children: [
            // Background Canvas (hanya redraw jika daftar strokes berubah)
            RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: DrawingBackgroundPainter(strokes: strokes),
              ),
            ),
            // Foreground Canvas (redraw real-time saat currentStroke / laserData berubah)
            RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: DrawingForegroundPainter(
                  currentStroke: currentStroke,
                  laserData: laserData,
                ),
              ),
            ),
          ],
        );

        if (!isInteractive) {
          return IgnorePointer(child: canvasContent);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => _handlePanStart(d, context, size),
          onPanUpdate: (d) => _handlePanUpdate(d, context, size),
          onPanEnd: _handlePanEnd,
          child: canvasContent,
        );
      },
    );
  }
}

void _drawStroke(Canvas canvas, Size size, DrawingStroke stroke) {
  if (stroke.points.isEmpty) return;
  final isHighlighter = stroke.isHighlighter;
  final baseColor = stroke.color;
  final paint = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  final scale = (size.width / 400.0).clamp(0.6, 2.5);
  if (isHighlighter) {
    paint.color = baseColor.withValues(alpha: 0.38);
    paint.strokeWidth = stroke.strokeWidth * scale;
    paint.blendMode = BlendMode.srcOver;
  } else {
    paint.color = baseColor.withValues(alpha: 0.95);
    paint.strokeWidth = stroke.strokeWidth * scale;
  }
  if (stroke.points.length == 1) {
    final point = stroke.points.first.toOffset(size);
    canvas.drawCircle(point, paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
    return;
  }
  final path = Path();
  final firstPoint = stroke.points.first.toOffset(size);
  path.moveTo(firstPoint.dx, firstPoint.dy);
  for (int i = 1; i < stroke.points.length; i++) {
    final p0 = stroke.points[i - 1].toOffset(size);
    final p1 = stroke.points[i].toOffset(size);
    final midPoint = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
    path.quadraticBezierTo(p0.dx, p0.dy, midPoint.dx, midPoint.dy);
  }
  final lastPoint = stroke.points.last.toOffset(size);
  path.lineTo(lastPoint.dx, lastPoint.dy);
  canvas.drawPath(path, paint);
}

class DrawingBackgroundPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  DrawingBackgroundPainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    for (final stroke in strokes) {
      _drawStroke(canvas, size, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant DrawingBackgroundPainter oldDelegate) {
    if (identical(oldDelegate.strokes, strokes)) return false;
    if (oldDelegate.strokes.length != strokes.length) return true;
    for (int i = 0; i < strokes.length; i++) {
      if (oldDelegate.strokes[i].id != strokes[i].id) return true;
      if (oldDelegate.strokes[i].points.length != strokes[i].points.length) return true;
    }
    return false;
  }
}

class DrawingForegroundPainter extends CustomPainter {
  final DrawingStroke? currentStroke;
  final LaserPointerData? laserData;

  DrawingForegroundPainter({this.currentStroke, this.laserData});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    if (currentStroke != null) {
      _drawStroke(canvas, size, currentStroke!);
    }
    if (laserData != null && laserData!.isActive) {
      _drawLaserPointer(canvas, size, laserData!);
    }
  }

  void _drawLaserPointer(Canvas canvas, Size size, LaserPointerData laser) {
    final center = Offset(laser.nx * size.width, laser.ny * size.height);
    final color = laser.color;
    final outerGlowPaint = Paint()
      ..color = color.withValues(alpha: 0.20)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawCircle(center, 20.0, outerGlowPaint);
    final midGlowPaint = Paint()
      ..color = color.withValues(alpha: 0.60)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(center, 11.0, midGlowPaint);
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.70)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawCircle(center, 13.0, ringPaint);
    final corePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 5.0, corePaint);
    final hotCenterPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 2.2, hotCenterPaint);
  }

  @override
  bool shouldRepaint(covariant DrawingForegroundPainter oldDelegate) {
    return oldDelegate.currentStroke != currentStroke ||
        oldDelegate.laserData != laserData;
  }
}
