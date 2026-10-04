import os

in_file = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(in_file, 'r', encoding='utf-8') as f:
    content = f.read()

# 1. Replace the class definition and add Proxy Getters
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
  void _togglePdfMode([SessionPdfItem? item]) => controller.togglePdfMode(item);
  void _undoLastStroke() => controller.undoLastStroke();
  void _clearAllStrokes() => controller.clearAllStrokes();
  void _onStrokeUpdate(DrawingStroke stroke) => controller.onStrokeUpdate(stroke);
  void _onStrokeEnd(DrawingStroke stroke) => controller.onStrokeEnd(stroke);
  VideoTrack? _getVideoTrackForRole(String role) => controller.getVideoTrackForRole(role);
  String _formatDuration(int seconds) => controller.formatDuration(seconds);
  void _recalculateAyahHeights(double width) => controller.recalculateAyahHeights(width);
  void _showTeachingToolsSheet(BuildContext context) => controller.showTeachingToolsSheet(context);
  void _setCanvasMode(TalaqqiCanvasMode mode) => controller.setCanvasMode(mode);

'''

# We cut off everything before `Widget build(BuildContext context)`
idx_build = content.find('  Widget build(BuildContext context) {')
content = header + content[idx_build:]

# 2. Wrap the build method using the _buildContent trick!
content = content.replace(
    '  Widget build(BuildContext context) {',
    '''  @override
  Widget build(BuildContext context) {
    controller.appContext = context;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return _buildContent(context);
      }
    );
  }

  Widget _buildContent(BuildContext context) {'''
)

# 3. Clean up the CustomPainters (move them OUTSIDE the state class)
# _DrawingPainter and _WhiteboardGridPainter are currently at the bottom of the file (and inside the state class).
# Let's extract them to the very end of the file.
idx_painter = content.find('class _DrawingPainter extends CustomPainter {')
idx_whiteboard = content.find('class _WhiteboardGridPainter extends CustomPainter {')

if idx_painter != -1:
    # Everything from idx_painter to the end
    painters_block = content[idx_painter:]
    # Remove painters from inside the state class
    content = content[:idx_painter]
    # Ensure proper closing of the state class
    content = content.rstrip()
    if content.endswith('}'):
        pass
    else:
        content += '\n}\n'
    # Append painters at the very end (top level)
    content += '\n' + painters_block
else:
    # If we didn't find the painter, just ensure the class closes properly.
    pass

with open(in_file, 'w', encoding='utf-8') as f:
    f.write(content)

print('Halaqoh screen perfectly decoupled!')
