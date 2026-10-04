import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../models/annotation_model.dart';

/// Badge indikator untuk santri yang menunjukkan bahwa guru sedang melakukan coretan
/// atau menampilkan papan tulis.
class TalaqqiStudentAnnotationBadge extends StatelessWidget {
  final TalaqqiCanvasMode canvasMode;

  const TalaqqiStudentAnnotationBadge({
    super.key,
    required this.canvasMode,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.brandGold.withValues(alpha: 0.4),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                canvasMode == TalaqqiCanvasMode.whiteboard
                    ? Icons.draw_rounded
                    : Icons.border_color_rounded,
                size: 14,
                color: AppColors.brandGold,
              ),
              const SizedBox(width: 6),
              Text(
                canvasMode == TalaqqiCanvasMode.whiteboard
                    ? 'Papan Tulis Ustadz'
                    : 'Anotasi Tajwid Ustadz',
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
    );
  }
}
