import os

in_file = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(in_file, 'r', encoding='utf-8') as f:
    lines = f.readlines()

build_idx = next(i for i, line in enumerate(lines) if 'Widget build(BuildContext context)' in line)
ui_content = ''.join(lines[build_idx:])
ui_content = ui_content.rstrip()
if ui_content.endswith('}'):
    ui_content = ui_content[:-1]

header = '''import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:livekit_client/livekit_client.dart';
import '../controllers/halaqoh_talaqqi_controller.dart';
import '../models/annotation_model.dart';
import '../models/halaqoh_model.dart';
import '../models/pdf_session_model.dart';
import '../widgets/annotation_toolbar.dart';
import '../widgets/interactive_drawing_canvas.dart';
import '../widgets/interactive_pdf_viewer.dart';
import '../widgets/mushaf_bottom_sheet.dart';
import '../../teacher/widgets/share_class_modal.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

class HalaqohTalaqqiScreen extends StatefulWidget {
  final String guruName;
  final String orgName;
  final String santriName;
  final String? orgId;
  final bool isGuru;
  final String classType;
  final String? halaqohTitle;
  final List<SessionPdfItem>? initialPdfs;
  final String? roomName;

  const HalaqohTalaqqiScreen({
    super.key,
    required this.guruName,
    required this.orgName,
    this.santriName = 'Santri',
    this.orgId,
    this.isGuru = true,
    this.classType = 'halaqoh',
    this.halaqohTitle,
    this.initialPdfs,
    this.roomName,
  });

  @override
  State<HalaqohTalaqqiScreen> createState() => _HalaqohTalaqqiScreenState();
}

class _HalaqohTalaqqiScreenState extends State<HalaqohTalaqqiScreen> {
  late HalaqohTalaqqiController controller;

  @override
  void initState() {
    super.initState();
    controller = HalaqohTalaqqiController(
      guruName: widget.guruName,
      orgName: widget.orgName,
      santriName: widget.santriName,
      orgId: widget.orgId,
      isGuru: widget.isGuru,
      classType: widget.classType,
      halaqohTitle: widget.halaqohTitle,
      initialPdfs: widget.initialPdfs,
      roomName: widget.roomName,
    );
    controller.init(context);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  // --- PROXY GETTERS ---
  String get _currentSessionId => controller.currentSessionId;
  String get _effectiveRoomName => controller.effectiveRoomName;
  bool get _isMicOn => controller.isMicOn;
  bool get _isCameraOn => controller.isCameraOn;
  bool get _isSpeakerOn => controller.isSpeakerOn;
  bool get _isHandRaised => controller.isHandRaised;
  bool get _isRemoteSantriOnline => controller.isRemoteSantriOnline;
  bool get _isRemoteGuruLive => controller.isRemoteGuruLive;
  String get _remoteSantriName => controller.remoteSantriName;
  String get _remoteGuruName => controller.remoteGuruName;
  bool get _areControlsVisible => controller.areControlsVisible;
  Map<String, HalaqohParticipant> get _halaqohRoster => controller.halaqohRoster;
  String? get _spotlightedStudentId => controller.spotlightedStudentId;
  bool get _isSpotlightedByTeacher => controller.isSpotlightedByTeacher;
  DateTime get _myJoinTime => controller.myJoinTime;
  GlobalKey get _teacherVideoKey => controller.teacherVideoKey;
  GlobalKey get _studentVideoKey => controller.studentVideoKey;
  bool get _isEndingSessionForAll => controller.isEndingSessionForAll;
  Room? get _livekitRoom => controller.livekitRoom;
  VideoTrack? get _localVideoTrack => controller.localVideoTrack;
  VideoTrack? get _remoteVideoTrack => controller.remoteVideoTrack;
  bool get _isLivekitConnected => controller.isLivekitConnected;
  bool get _isCameraLoading => controller.isCameraLoading;
  ConnectionQuality get _localConnectionQuality => controller.localConnectionQuality;
  ConnectionQuality get _remoteConnectionQuality => controller.remoteConnectionQuality;
  bool get _isMushafOpen => controller.isMushafOpen;
  TalaqqiCanvasMode get _canvasMode => controller.canvasMode;
  int get _currentSurahNumber => controller.currentSurahNumber;
  String get _currentSurahName => controller.currentSurahName;
  List<QuranAyatItem> get _currentVerses => controller.currentVerses;
  bool get _isLoadingVerses => controller.isLoadingVerses;
  List<SessionPdfItem> get _sessionPdfs => controller.sessionPdfs;
  SessionPdfItem? get _activePdf => controller.activePdf;
  PdfSyncState get _pdfSyncState => controller.pdfSyncState;
  List<DrawingStroke> get _drawingStrokes => controller.drawingStrokes;
  DrawingStroke? get _currentDrawingStroke => controller.currentDrawingStroke;
  AnnotationToolType get _activeAnnotationTool => controller.activeAnnotationTool;
  Color get _activeAnnotationColor => controller.activeAnnotationColor;
  bool get _isDrawingActive => controller.isDrawingActive;
  bool get _isStrokesVisible => controller.isStrokesVisible;
  LaserPointerData? get _activeLaserData => controller.activeLaserData;
  ValueNotifier<int> get _canvasUpdateNotifier => controller.canvasUpdateNotifier;
  ScrollController get _mushafScrollController => controller.mushafScrollController;
  double get _mushafFontSizeMultiplier => controller.mushafFontSizeMultiplier;
  List<double> get _cachedVirtualAyahHeights => controller.cachedVirtualAyahHeights;
  List<double> get _cachedCumulativePhysicalHeights => controller.cachedCumulativePhysicalHeights;
  ValueNotifier<int> get _sessionSecondsNotifier => controller.sessionSecondsNotifier;
  String get _effectiveOrgId => controller.effectiveOrgId;
  String get _effectiveClassType => controller.effectiveClassType;

  void _toggleControlsVisibility() => controller.toggleControlsVisibility();
  void _toggleMic() => controller.toggleMic();
  void _toggleCamera() => controller.toggleCamera();
  void _toggleSpeaker() => controller.toggleSpeaker();
  void _toggleHandRaise() => controller.toggleHandRaise();
  void _onUserInteracted() => controller.onUserInteracted();
  void _showHalaqohRosterSheet() => controller.showHalaqohRosterSheet();
  void _confirmEndCall() => controller.confirmEndCall();
  void _openMushafSelector() => controller.openMushafSelector();
  void _closeMushafOrWhiteboard() => controller.closeMushafOrWhiteboard();
  void _togglePdfMode(SessionPdfItem item) => controller.togglePdfMode(item);
  void _undoLastStroke() => controller.undoLastStroke();
  void _clearAllStrokes() => controller.clearAllStrokes();
  void _onStrokeUpdate(DrawingStroke stroke) => controller.onStrokeUpdate(stroke);
  void _onStrokeEnd(DrawingStroke stroke) => controller.onStrokeEnd(stroke);
  VideoTrack? _getVideoTrackForRole(String role) => controller.getVideoTrackForRole(role);
  String _formatDuration(int seconds) => controller.formatDuration(seconds);
  void _recalculateAyahHeights(double width) => controller.recalculateAyahHeights(width);

'''

ui_content = ui_content.replace('Widget build(BuildContext context) {', 'Widget build(BuildContext context) {\n    controller.appContext = context;\n    return AnimatedBuilder(\n      animation: controller,\n      builder: (context, child) {')
ui_content += '\n      },\n    );\n  }'

final_content = header + ui_content + '\n}\n'

idx_painter = final_content.find('class _DrawingPainter extends CustomPainter {')
if idx_painter != -1:
    painter_class = final_content[idx_painter:]
    final_content = final_content[:idx_painter]
    final_content = final_content.rstrip()
    while final_content.endswith('}'):
        final_content = final_content[:-1].rstrip()
    final_content += '\n}\n\n' + painter_class
    
idx_whiteboard = final_content.find('class _WhiteboardGridPainter extends CustomPainter {')
if idx_whiteboard != -1:
    whiteboard_class = final_content[idx_whiteboard:]
    final_content = final_content[:idx_whiteboard]
    final_content = final_content.rstrip()
    while final_content.endswith('}'):
        final_content = final_content[:-1].rstrip()
    final_content += '\n}\n\n' + whiteboard_class


with open(in_file, 'w', encoding='utf-8') as f:
    f.write(final_content)

print('Halaqoh screen fully cleaned up safely!')
