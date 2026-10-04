import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/quran_data_service.dart';
import '../models/annotation_model.dart';
import '../controllers/talaqqi_annotation_controller.dart';
import 'interactive_drawing_canvas.dart';

class TalaqqiMushafAyatTile extends ConsumerWidget {
  final double cardWidth;
  final double physicalHeight;
  final double virtualHeight;
  final double virtualFontSize;
  final QuranAyatItem ayat;
  final int currentSurahNumber;
  
  final double virtualMushafWidth;
  final double virtualHorizontalPadding;
  final double virtualVerticalPadding;

  final bool isGuru;
  final bool isDrawingActive;
  final bool isStrokesVisible;
  final AnnotationToolType activeAnnotationTool;
  final Color activeAnnotationColor;

  final void Function(DrawingStroke)? onStrokeUpdateBroadcast;
  final void Function(DrawingStroke)? onStrokeEndBroadcast;
  final void Function(String)? onStrokeErasedBroadcast;

  const TalaqqiMushafAyatTile({
    super.key,
    required this.cardWidth,
    required this.physicalHeight,
    required this.virtualHeight,
    required this.virtualFontSize,
    required this.ayat,
    required this.currentSurahNumber,
    required this.virtualMushafWidth,
    required this.virtualHorizontalPadding,
    required this.virtualVerticalPadding,
    required this.isGuru,
    required this.isDrawingActive,
    required this.isStrokesVisible,
    required this.activeAnnotationTool,
    required this.activeAnnotationColor,
    this.onStrokeUpdateBroadcast,
    this.onStrokeEndBroadcast,
    this.onStrokeErasedBroadcast,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(talaqqiAnnotationProvider.notifier);

    final ayatStrokes = ref.watch(talaqqiAnnotationProvider.select((s) => s.drawingStrokes))
        .where((s) => s.surahNumber == currentSurahNumber && s.ayahNumber == ayat.ayat)
        .toList();
        
    final currentStroke = ref.watch(talaqqiAnnotationProvider.select((s) {
      final curr = s.currentDrawingStroke;
      if (curr?.surahNumber == currentSurahNumber && curr?.ayahNumber == ayat.ayat) {
        return curr;
      }
      return null;
    }));

    final laserData = ref.watch(talaqqiAnnotationProvider.select((s) {
      final l = s.activeLaserData;
      if (l != null && l.isActive && (l.surahNumber == null || l.surahNumber == currentSurahNumber) && l.ayahNumber == ayat.ayat) {
        return l;
      }
      return null;
    }));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      width: cardWidth,
      height: physicalHeight,
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: virtualMushafWidth,
          height: virtualHeight,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.035),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: virtualHorizontalPadding,
                      vertical: virtualVerticalPadding,
                    ),
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Text(
                        ayat.teksArab,
                        textScaler: TextScaler.noScaling,
                        strutStyle: StrutStyle(
                          fontFamily: 'UthmanicNeo',
                          fontSize: virtualFontSize,
                          height: 2.3,
                          forceStrutHeight: true,
                        ),
                        style: TextStyle(
                          fontFamily: 'UthmanicNeo',
                          fontSize: virtualFontSize,
                          height: 2.3,
                          color: const Color(0xFFF8FAFC),
                          letterSpacing: 0,
                        ),
                        textAlign: TextAlign.right,
                        textDirection: TextDirection.rtl,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: InteractiveDrawingCanvas(
                      strokes: ayatStrokes,
                      currentStroke: currentStroke,
                      laserData: laserData,
                      isInteractive: isGuru && isDrawingActive,
                      isVisible: isStrokesVisible,
                      currentTool: activeAnnotationTool,
                      selectedColor: activeAnnotationColor,
                      ayahNumber: ayat.ayat,
                      surahNumber: currentSurahNumber,
                      onStrokeStart: (stroke) {
                        final newStroke = stroke.copyWith(ayahNumber: ayat.ayat, surahNumber: currentSurahNumber);
                        controller.startStroke(newStroke);
                        onStrokeUpdateBroadcast?.call(newStroke);
                      },
                      onStrokeUpdate: (stroke) {
                        final newStroke = stroke.copyWith(ayahNumber: ayat.ayat, surahNumber: currentSurahNumber);
                        controller.updateStroke(newStroke);
                        onStrokeUpdateBroadcast?.call(newStroke);
                      },
                      onStrokeEnd: (stroke) {
                        final newStroke = stroke.copyWith(ayahNumber: ayat.ayat, surahNumber: currentSurahNumber);
                        controller.endStroke(newStroke);
                        onStrokeEndBroadcast?.call(newStroke);
                      },
                      onStrokeErased: (id) {
                        controller.eraseStroke(id);
                        onStrokeErasedBroadcast?.call(id);
                      },
                      onLaserPointerMoved: controller.updateLaserPointer,
                      onLaserPointerEnded: controller.endLaserPointer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
