import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../models/annotation_model.dart';
import 'whiteboard_grid_painter.dart';
import 'interactive_drawing_canvas.dart';

/// Kanvas Papan Tulis Digital (Whiteboard) untuk sesi Talaqqi.
/// Merender grid latar belakang, badge status, dan layer coretan interaktif.
class TalaqqiWhiteboardCanvas extends StatelessWidget {
  final bool isGuru;
  final bool isDrawingActive;
  final bool isStrokesVisible;
  final AnnotationToolType activeAnnotationTool;
  final Color activeAnnotationColor;
  final ValueNotifier<int> canvasUpdateNotifier;
  final List<DrawingStroke> drawingStrokes;
  final DrawingStroke? currentDrawingStroke;
  final LaserPointerData? activeLaserData;

  // Callbacks
  final void Function(DrawingStroke) onStrokeStart;
  final void Function(DrawingStroke) onStrokeUpdate;
  final void Function(DrawingStroke) onStrokeEnd;
  final void Function(String) onStrokeErased;
  final void Function(LaserPointerData) onLaserMoved;
  final VoidCallback onLaserEnded;

  const TalaqqiWhiteboardCanvas({
    super.key,
    required this.isGuru,
    required this.isDrawingActive,
    required this.isStrokesVisible,
    required this.activeAnnotationTool,
    required this.activeAnnotationColor,
    required this.canvasUpdateNotifier,
    required this.drawingStrokes,
    this.currentDrawingStroke,
    this.activeLaserData,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
    required this.onStrokeEnd,
    required this.onStrokeErased,
    required this.onLaserMoved,
    required this.onLaserEnded,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.brandGold.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18.8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Pola Grid / Titik Papan Tulis
            CustomPaint(
              painter: WhiteboardGridPainter(),
            ),

            // Header Badge Papan Tulis
            Positioned(
              top: 10,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.brandGold.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.draw_rounded, size: 13, color: AppColors.brandGold),
                    const SizedBox(width: 5),
                    Text(
                      'Papan Tulis Halaqoh Live',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Kanvas Anotasi Papan Tulis Ter-normalisasi
            ValueListenableBuilder<int>(
              valueListenable: canvasUpdateNotifier,
              builder: (context, _, __) {
                return InteractiveDrawingCanvas(
                  strokes: drawingStrokes.where((s) => s.ayahNumber == null).toList(),
                  currentStroke: currentDrawingStroke?.ayahNumber == null ? currentDrawingStroke : null,
                  laserData: (activeLaserData != null && activeLaserData!.isActive && activeLaserData!.ayahNumber == null)
                      ? activeLaserData
                      : null,
                  isInteractive: isGuru && isDrawingActive,
                  isVisible: isStrokesVisible,
                  currentTool: activeAnnotationTool,
                  selectedColor: activeAnnotationColor,
                  onStrokeStart: onStrokeStart,
                  onStrokeUpdate: onStrokeUpdate,
                  onStrokeEnd: onStrokeEnd,
                  onStrokeErased: onStrokeErased,
                  onLaserPointerMoved: onLaserMoved,
                  onLaserPointerEnded: onLaserEnded,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
