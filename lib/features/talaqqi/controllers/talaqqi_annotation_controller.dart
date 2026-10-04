import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/annotation_model.dart';

// State Object untuk Anotasi
class TalaqqiAnnotationState {
  final List<DrawingStroke> drawingStrokes;
  final DrawingStroke? currentDrawingStroke;
  final AnnotationToolType activeAnnotationTool;
  final Color activeAnnotationColor;
  final bool isDrawingActive;
  final bool isStrokesVisible;
  final LaserPointerData? activeLaserData;
  final TalaqqiCanvasMode canvasMode;

  TalaqqiAnnotationState({
    this.drawingStrokes = const [],
    this.currentDrawingStroke,
    this.activeAnnotationTool = AnnotationToolType.pen,
    this.activeAnnotationColor = const Color(0xFFF59E0B),
    this.isDrawingActive = false,
    this.isStrokesVisible = true,
    this.activeLaserData,
    this.canvasMode = TalaqqiCanvasMode.mushaf,
  });

  TalaqqiAnnotationState copyWith({
    List<DrawingStroke>? drawingStrokes,
    DrawingStroke? currentDrawingStroke,
    AnnotationToolType? activeAnnotationTool,
    Color? activeAnnotationColor,
    bool? isDrawingActive,
    bool? isStrokesVisible,
    LaserPointerData? activeLaserData,
    TalaqqiCanvasMode? canvasMode,
    bool clearCurrentStroke = false,
    bool clearLaserData = false,
  }) {
    return TalaqqiAnnotationState(
      drawingStrokes: drawingStrokes ?? this.drawingStrokes,
      currentDrawingStroke: clearCurrentStroke ? null : (currentDrawingStroke ?? this.currentDrawingStroke),
      activeAnnotationTool: activeAnnotationTool ?? this.activeAnnotationTool,
      activeAnnotationColor: activeAnnotationColor ?? this.activeAnnotationColor,
      isDrawingActive: isDrawingActive ?? this.isDrawingActive,
      isStrokesVisible: isStrokesVisible ?? this.isStrokesVisible,
      activeLaserData: clearLaserData ? null : (activeLaserData ?? this.activeLaserData),
      canvasMode: canvasMode ?? this.canvasMode,
    );
  }
}

// Provider untuk AnnotationController
final talaqqiAnnotationProvider = NotifierProvider<TalaqqiAnnotationController, TalaqqiAnnotationState>(() {
  return TalaqqiAnnotationController();
});

class TalaqqiAnnotationController extends Notifier<TalaqqiAnnotationState> {
  @override
  TalaqqiAnnotationState build() {
    return TalaqqiAnnotationState();
  }

  Timer? _laserFadeTimer;

  // Dipanggil oleh Canvas saat stroke dimulai
  void startStroke(DrawingStroke stroke) {
    state = state.copyWith(currentDrawingStroke: stroke);
  }

  // Dipanggil oleh Canvas saat stroke sedang digambar (drag update)
  void updateStroke(DrawingStroke stroke) {
    state = state.copyWith(currentDrawingStroke: stroke);
  }

  // Dipanggil oleh Canvas saat stroke selesai
  void endStroke(DrawingStroke stroke) {
    state = state.copyWith(
      drawingStrokes: [...state.drawingStrokes, stroke],
      clearCurrentStroke: true,
    );
  }

  // Menghapus stroke (eraser)
  void eraseStroke(String strokeId) {
    state = state.copyWith(
      drawingStrokes: state.drawingStrokes.where((s) => s.id != strokeId).toList(),
    );
  }

  // Sinkronisasi data dari LiveKit SFU (Data Remote)
  void syncStrokesFromRemote(List<DrawingStroke> remoteStrokes) {
    state = state.copyWith(drawingStrokes: remoteStrokes);
  }

  // Memasukkan goresan tunggal dari remote
  void addRemoteStroke(DrawingStroke stroke) {
    state = state.copyWith(drawingStrokes: [...state.drawingStrokes, stroke]);
  }

  void updateRemoteStrokeProgress(DrawingStroke stroke) {
    state = state.copyWith(currentDrawingStroke: stroke);
  }

  void removeRemoteStroke(String strokeId) {
    eraseStroke(strokeId);
  }

  void clearAllRemoteStrokes() {
    state = state.copyWith(drawingStrokes: [], clearCurrentStroke: true);
  }

  // Laser Pointer Update
  void updateLaserPointer(LaserPointerData laserData) {
    state = state.copyWith(activeLaserData: laserData);
    
    _laserFadeTimer?.cancel();
    _laserFadeTimer = Timer(const Duration(milliseconds: 1500), () {
      endLaserPointer();
    });
  }

  void endLaserPointer() {
    state = state.copyWith(clearLaserData: true);
    _laserFadeTimer?.cancel();
  }

  // Toolbar Actions
  void setTool(AnnotationToolType tool) {
    state = state.copyWith(activeAnnotationTool: tool);
  }

  void setColor(Color color) {
    state = state.copyWith(activeAnnotationColor: color);
  }

  void toggleDrawingActive() {
    state = state.copyWith(isDrawingActive: !state.isDrawingActive);
  }

  void toggleStrokesVisibility() {
    state = state.copyWith(isStrokesVisible: !state.isStrokesVisible);
  }

  void setCanvasMode(TalaqqiCanvasMode mode) {
    state = state.copyWith(canvasMode: mode);
  }

  void clearAllStrokes() {
    state = state.copyWith(drawingStrokes: []);
  }

  void undoLastStroke(int? currentSurahNumber) {
    if (state.drawingStrokes.isEmpty) return;

    if (state.canvasMode == TalaqqiCanvasMode.whiteboard) {
      final whiteboardStrokes = state.drawingStrokes.where((s) => s.ayahNumber == null).toList();
      if (whiteboardStrokes.isNotEmpty) {
        final strokeToRemove = whiteboardStrokes.last;
        eraseStroke(strokeToRemove.id);
      }
    } else {
      final mushafStrokes = state.drawingStrokes.where((s) => s.surahNumber == currentSurahNumber).toList();
      if (mushafStrokes.isNotEmpty) {
        final strokeToRemove = mushafStrokes.last;
        eraseStroke(strokeToRemove.id);
      }
    }
  }
}
