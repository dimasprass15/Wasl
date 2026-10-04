import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import '../models/halaqoh_model.dart';
import '../models/pdf_session_model.dart';
import '../models/annotation_model.dart';
import '../../../core/services/quran_data_service.dart';

class TalaqqiRoomState {
  final String currentSessionId;
  final String effectiveRoomName;
  final bool isMicOn;
  final bool isCameraOn;
  final bool isSpeakerOn;
  final bool isHandRaised;
  final bool isRemoteSantriOnline;
  final bool isRemoteGuruLive;
  final String remoteSantriName;
  final String remoteGuruName;
  final bool isRemoteSantriHandRaised;
  final bool isRemoteSantriMicOn;
  final bool isRemoteGuruMicOn;
  final bool isRemoteSantriCameraOn;
  final bool isRemoteGuruCameraOn;
  final bool areControlsVisible;
  final Map<String, HalaqohParticipant> halaqohRoster;
  final bool isSpotlightedByTeacher;
  final DateTime? myJoinTime;
  final String? spotlightedStudentId;
  final String? spotlightedStudentName;
  final bool isEndingSessionForAll;
  final bool isTeacherTemporaryAway;
  final bool isTeacherReconnecting;
  final bool isLocalReconnecting;
  final int teacherDisconnectedSeconds;
  final bool isSessionEndedDialogShown;
  final bool isLivekitConnected;
  final bool isCameraLoading;
  final ConnectionQuality localConnectionQuality;
  final ConnectionQuality remoteConnectionQuality;
  final bool isMushafOpen;
  final TalaqqiCanvasMode canvasMode;
  final int currentSurahNumber;
  final String currentSurahName;
  final List<QuranAyatItem> currentVerses;
  final bool isLoadingVerses;
  final List<SessionPdfItem> sessionPdfs;
  final SessionPdfItem? activePdf;
  final PdfSyncState pdfSyncState;
  final List<DrawingStroke> drawingStrokes;
  final DrawingStroke? currentDrawingStroke;
  final AnnotationToolType activeAnnotationTool;
  final Color activeAnnotationColor;
  final bool isDrawingActive;
  final bool isStrokesVisible;
  final LaserPointerData? activeLaserData;
  final int lastLaserBroadcastTime;
  final double mushafFontSizeMultiplier;
  final List<double> cachedVirtualAyahHeights;
  final List<double> cachedCumulativePhysicalHeights;
  final double lastMeasuredCardWidth;
  final double lastMeasuredFontMultiplier;
  final int lastTeacherHeartbeatReceivedTime;
  final String effectiveOrgId;
  final String? effectiveClassType;

  TalaqqiRoomState({
    this.currentSessionId = '',
    this.effectiveRoomName = '',
    this.isMicOn = false,
    this.isCameraOn = false,
    this.isSpeakerOn = true,
    this.isHandRaised = false,
    this.isRemoteSantriOnline = false,
    this.isRemoteGuruLive = false,
    this.remoteSantriName = 'Santri',
    this.remoteGuruName = 'Ustadz Pengampu',
    this.isRemoteSantriHandRaised = false,
    this.isRemoteSantriMicOn = false,
    this.isRemoteGuruMicOn = false,
    this.isRemoteSantriCameraOn = false,
    this.isRemoteGuruCameraOn = false,
    this.areControlsVisible = true,
    this.halaqohRoster = const {},
    this.isSpotlightedByTeacher = false,
    this.myJoinTime,
    this.spotlightedStudentId,
    this.spotlightedStudentName,
    this.isEndingSessionForAll = false,
    this.isTeacherTemporaryAway = false,
    this.isTeacherReconnecting = false,
    this.isLocalReconnecting = false,
    this.teacherDisconnectedSeconds = 0,
    this.isSessionEndedDialogShown = false,
    this.isLivekitConnected = false,
    this.isCameraLoading = false,
    this.localConnectionQuality = ConnectionQuality.unknown,
    this.remoteConnectionQuality = ConnectionQuality.unknown,
    this.isMushafOpen = false,
    this.canvasMode = TalaqqiCanvasMode.mushaf,
    this.currentSurahNumber = 1,
    this.currentSurahName = 'Al-Fatihah',
    this.currentVerses = const [],
    this.isLoadingVerses = false,
    this.sessionPdfs = const [],
    this.activePdf,
    this.pdfSyncState = const PdfSyncState(),
    this.drawingStrokes = const [],
    this.currentDrawingStroke,
    this.activeAnnotationTool = AnnotationToolType.pen,
    this.activeAnnotationColor = const Color(0xFFF59E0B),
    this.isDrawingActive = false,
    this.isStrokesVisible = true,
    this.activeLaserData,
    this.lastLaserBroadcastTime = 0,
    this.mushafFontSizeMultiplier = 1.0,
    this.cachedVirtualAyahHeights = const [],
    this.cachedCumulativePhysicalHeights = const [],
    this.lastMeasuredCardWidth = 0.0,
    this.lastMeasuredFontMultiplier = 1.0,
    this.lastTeacherHeartbeatReceivedTime = 0,
    this.effectiveOrgId = '',
    this.effectiveClassType,
  });

  TalaqqiRoomState copyWith({
    String? currentSessionId,
    String? effectiveRoomName,
    bool? isMicOn,
    bool? isCameraOn,
    bool? isSpeakerOn,
    bool? isHandRaised,
    bool? isRemoteSantriOnline,
    bool? isRemoteGuruLive,
    String? remoteSantriName,
    String? remoteGuruName,
    bool? isRemoteSantriHandRaised,
    bool? isRemoteSantriMicOn,
    bool? isRemoteGuruMicOn,
    bool? isRemoteSantriCameraOn,
    bool? isRemoteGuruCameraOn,
    bool? areControlsVisible,
    Map<String, HalaqohParticipant>? halaqohRoster,
    bool? isSpotlightedByTeacher,
    DateTime? myJoinTime,
    String? spotlightedStudentId,
    String? spotlightedStudentName,
    bool? isEndingSessionForAll,
    bool? isTeacherTemporaryAway,
    bool? isTeacherReconnecting,
    bool? isLocalReconnecting,
    int? teacherDisconnectedSeconds,
    bool? isSessionEndedDialogShown,
    bool? isLivekitConnected,
    bool? isCameraLoading,
    ConnectionQuality? localConnectionQuality,
    ConnectionQuality? remoteConnectionQuality,
    bool? isMushafOpen,
    TalaqqiCanvasMode? canvasMode,
    int? currentSurahNumber,
    String? currentSurahName,
    List<QuranAyatItem>? currentVerses,
    bool? isLoadingVerses,
    List<SessionPdfItem>? sessionPdfs,
    SessionPdfItem? activePdf,
    PdfSyncState? pdfSyncState,
    List<DrawingStroke>? drawingStrokes,
    DrawingStroke? currentDrawingStroke,
    AnnotationToolType? activeAnnotationTool,
    Color? activeAnnotationColor,
    bool? isDrawingActive,
    bool? isStrokesVisible,
    LaserPointerData? activeLaserData,
    int? lastLaserBroadcastTime,
    double? mushafFontSizeMultiplier,
    List<double>? cachedVirtualAyahHeights,
    List<double>? cachedCumulativePhysicalHeights,
    double? lastMeasuredCardWidth,
    double? lastMeasuredFontMultiplier,
    int? lastTeacherHeartbeatReceivedTime,
    String? effectiveOrgId,
    String? effectiveClassType,
  }) {
    return TalaqqiRoomState(
      currentSessionId: currentSessionId ?? this.currentSessionId,
      effectiveRoomName: effectiveRoomName ?? this.effectiveRoomName,
      isMicOn: isMicOn ?? this.isMicOn,
      isCameraOn: isCameraOn ?? this.isCameraOn,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isHandRaised: isHandRaised ?? this.isHandRaised,
      isRemoteSantriOnline: isRemoteSantriOnline ?? this.isRemoteSantriOnline,
      isRemoteGuruLive: isRemoteGuruLive ?? this.isRemoteGuruLive,
      remoteSantriName: remoteSantriName ?? this.remoteSantriName,
      remoteGuruName: remoteGuruName ?? this.remoteGuruName,
      isRemoteSantriHandRaised: isRemoteSantriHandRaised ?? this.isRemoteSantriHandRaised,
      isRemoteSantriMicOn: isRemoteSantriMicOn ?? this.isRemoteSantriMicOn,
      isRemoteGuruMicOn: isRemoteGuruMicOn ?? this.isRemoteGuruMicOn,
      isRemoteSantriCameraOn: isRemoteSantriCameraOn ?? this.isRemoteSantriCameraOn,
      isRemoteGuruCameraOn: isRemoteGuruCameraOn ?? this.isRemoteGuruCameraOn,
      areControlsVisible: areControlsVisible ?? this.areControlsVisible,
      halaqohRoster: halaqohRoster ?? this.halaqohRoster,
      isSpotlightedByTeacher: isSpotlightedByTeacher ?? this.isSpotlightedByTeacher,
      myJoinTime: myJoinTime ?? this.myJoinTime,
      spotlightedStudentId: spotlightedStudentId ?? this.spotlightedStudentId,
      spotlightedStudentName: spotlightedStudentName ?? this.spotlightedStudentName,
      isEndingSessionForAll: isEndingSessionForAll ?? this.isEndingSessionForAll,
      isTeacherTemporaryAway: isTeacherTemporaryAway ?? this.isTeacherTemporaryAway,
      isTeacherReconnecting: isTeacherReconnecting ?? this.isTeacherReconnecting,
      isLocalReconnecting: isLocalReconnecting ?? this.isLocalReconnecting,
      teacherDisconnectedSeconds: teacherDisconnectedSeconds ?? this.teacherDisconnectedSeconds,
      isSessionEndedDialogShown: isSessionEndedDialogShown ?? this.isSessionEndedDialogShown,
      isLivekitConnected: isLivekitConnected ?? this.isLivekitConnected,
      isCameraLoading: isCameraLoading ?? this.isCameraLoading,
      localConnectionQuality: localConnectionQuality ?? this.localConnectionQuality,
      remoteConnectionQuality: remoteConnectionQuality ?? this.remoteConnectionQuality,
      isMushafOpen: isMushafOpen ?? this.isMushafOpen,
      canvasMode: canvasMode ?? this.canvasMode,
      currentSurahNumber: currentSurahNumber ?? this.currentSurahNumber,
      currentSurahName: currentSurahName ?? this.currentSurahName,
      currentVerses: currentVerses ?? this.currentVerses,
      isLoadingVerses: isLoadingVerses ?? this.isLoadingVerses,
      sessionPdfs: sessionPdfs ?? this.sessionPdfs,
      activePdf: activePdf ?? this.activePdf,
      pdfSyncState: pdfSyncState ?? this.pdfSyncState,
      drawingStrokes: drawingStrokes ?? this.drawingStrokes,
      currentDrawingStroke: currentDrawingStroke ?? this.currentDrawingStroke,
      activeAnnotationTool: activeAnnotationTool ?? this.activeAnnotationTool,
      activeAnnotationColor: activeAnnotationColor ?? this.activeAnnotationColor,
      isDrawingActive: isDrawingActive ?? this.isDrawingActive,
      isStrokesVisible: isStrokesVisible ?? this.isStrokesVisible,
      activeLaserData: activeLaserData ?? this.activeLaserData,
      lastLaserBroadcastTime: lastLaserBroadcastTime ?? this.lastLaserBroadcastTime,
      mushafFontSizeMultiplier: mushafFontSizeMultiplier ?? this.mushafFontSizeMultiplier,
      cachedVirtualAyahHeights: cachedVirtualAyahHeights ?? this.cachedVirtualAyahHeights,
      cachedCumulativePhysicalHeights: cachedCumulativePhysicalHeights ?? this.cachedCumulativePhysicalHeights,
      lastMeasuredCardWidth: lastMeasuredCardWidth ?? this.lastMeasuredCardWidth,
      lastMeasuredFontMultiplier: lastMeasuredFontMultiplier ?? this.lastMeasuredFontMultiplier,
      lastTeacherHeartbeatReceivedTime: lastTeacherHeartbeatReceivedTime ?? this.lastTeacherHeartbeatReceivedTime,
      effectiveOrgId: effectiveOrgId ?? this.effectiveOrgId,
      effectiveClassType: effectiveClassType ?? this.effectiveClassType,
    );
  }
}
