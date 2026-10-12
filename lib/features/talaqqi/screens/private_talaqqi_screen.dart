import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:uuid/uuid.dart';
import 'package:livekit_client/livekit_client.dart';
import '../../../core/services/livekit_service.dart';
import '../../../core/services/pdf_storage_service.dart';
import '../../../core/services/quran_data_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../models/annotation_model.dart';
import '../models/halaqoh_model.dart';
import '../models/pdf_session_model.dart';
import '../widgets/annotation_toolbar.dart';
import '../widgets/interactive_drawing_canvas.dart';
import '../widgets/interactive_pdf_viewer.dart';
import '../widgets/mushaf_bottom_sheet.dart';
import '../../teacher/widgets/share_class_modal.dart';
import '../widgets/talaqqi_participant_card.dart';
import '../../../core/utils/pip_helper.dart';

part 'private_talaqqi_mushaf_ext.dart';
part 'private_talaqqi_livekit_ext.dart';
part 'private_talaqqi_navbar.dart';
part 'private_talaqqi_video_grid.dart';
part 'private_talaqqi_logic_ext.dart';

// Multi-Device Deterministic Virtual Coordinate System
const double kVirtualMushafWidth = 420.0;
const double kVirtualHorizontalPadding = 18.0;
const double kVirtualVerticalPadding = 14.0;
const double kVirtualTextWidth = kVirtualMushafWidth - (kVirtualHorizontalPadding * 2); // 384.0

class PrivateTalaqqiScreen extends StatefulWidget {
  final String guruName;
  final String orgName;
  final String santriName;
  final String? orgId;
  final bool isGuru;
  final String classType;
  final String? halaqohTitle;
  final List<SessionPdfItem>? initialPdfs;
  final String? roomName;

  const PrivateTalaqqiScreen({
    super.key,
    required this.guruName,
    required this.orgName,
    this.santriName = 'Santri',
    this.orgId,
    this.isGuru = true,
    this.classType = 'private',
    this.halaqohTitle,
    this.initialPdfs,
    this.roomName,
  });

  @override
  State<PrivateTalaqqiScreen> createState() => _PrivateTalaqqiScreenState();
}

class _PrivateTalaqqiScreenState extends State<PrivateTalaqqiScreen> {
  // Status Panggilan & Media (Zoom-Style Unique Session ID)
  String _currentSessionId = '';
  String _effectiveRoomName = '';
  bool _isMicOn = false;
  bool _isCameraOn = false;
  bool _isSpeakerOn = true;
  bool _isHandRaised = false;
  bool _isRemoteSantriOnline = false;
  bool _isRemoteGuruLive = false;
  String _remoteSantriName = 'Santri';
  String _remoteGuruName = 'Ustadz Pengampu';
  bool _isRemoteSantriHandRaised = false;
  bool _isRemoteSantriMicOn = false;
  bool _isRemoteGuruMicOn = false;
  bool _isRemoteSantriCameraOn = false;
  bool _isRemoteGuruCameraOn = false;

  // Immersive Mode: Tap to Toggle Controls Visibility (Ala Zoom & Google Meet)
  bool _areControlsVisible = true;

  // Multi-Participant Halaqoh Mode State
  final Map<String, HalaqohParticipant> _halaqohRoster = {};
  String? _spotlightedStudentId;
  String? _spotlightedStudentName;
  bool _isSpotlightedByTeacher = false;
  final DateTime _myJoinTime = DateTime.now();

  // Persistent GlobalKeys untuk VideoTrackRenderer agar elemen video di Web tidak dihancurkan
  // dan dibuat ulang (reparenting) saat berganti antara Solo Stage dan Dual Stage di Halaqoh.
  final GlobalKey _teacherVideoKey = GlobalKey(debugLabel: 'teacher_video_key');
  final GlobalKey _studentVideoKey = GlobalKey(debugLabel: 'student_video_key');

  Timer? _privateOccupancyUnlockTimer;
  DateTime? _lastPoorNetworkWarning;

  Completer<String>? _privateRoomReady;
  int _resumedStudentCount = 0;
  String _resumedStudentName = '';

  bool _isPlaceholderPrivateRoom(String room) {
    if (room.isEmpty) return true;
    if (room.endsWith('_closed')) return true;
    if (room.contains('_room')) return true;
    if (_effectiveOrgId.isNotEmpty && room == 'private_$_effectiveOrgId') return true;
    return false;
  }

  Future<String> _ensurePrivateSessionRoom(String orgId) async {
    if (!_isPlaceholderPrivateRoom(_effectiveRoomName)) {
      return _effectiveRoomName;
    }
    if (_privateRoomReady != null) {
      return _privateRoomReady!.future;
    }
    _privateRoomReady = Completer<String>();
    try {
      final active = await SupabaseService.fetchActiveSession(orgId);
      final liveRoom = (active?['room_name'] ?? '').toString();
      final isLive = active != null &&
          (active['is_live'] == true || active['is_live'] == 1 || active['is_live'] == 'true') &&
          liveRoom.isNotEmpty &&
          !liveRoom.endsWith('_closed');
      if (isLive) {
        _effectiveRoomName = liveRoom;
        _resumedStudentCount = (active['active_student_count'] as num?)?.toInt() ?? 0;
        _resumedStudentName = (active['active_student_name'] ?? '').toString().trim();
      } else {
        if (_currentSessionId.isEmpty) {
          _currentSessionId = const Uuid().v4().replaceAll('-', '').substring(0, 8);
        }
        _effectiveRoomName = 'private_${orgId}_$_currentSessionId';
      }
      if (!_privateRoomReady!.isCompleted) {
        _privateRoomReady!.complete(_effectiveRoomName);
      }
      return _effectiveRoomName;
    } catch (e) {
      final pending = _privateRoomReady;
      _privateRoomReady = null;
      if (pending != null && !pending.isCompleted) {
        pending.completeError(e);
      }
      rethrow;
    }
  }

  // Alur Keluar Sesi & Gangguan Sinyal (Reconnecting / Temporary Away)
  bool _isEndingSessionForAll = false;
  bool _isTeacherTemporaryAway = false;
  bool _isTeacherReconnecting = false;
  bool _isLocalReconnecting = false;
  int _teacherDisconnectedSeconds = 0;
  Timer? _reconnectTimer;
  bool _isSessionEndedDialogShown = false;

  // Kontrol Guru: Status Bisukan Semua Santri (Toggle Mute All)
  bool _isAllMuted = false;
  bool _isMuteAllLoading = false;

  // LiveKit SFU Video Call Room, Tracks & Network Quality
  Room? _livekitRoom;
  EventsListener<RoomEvent>? _livekitListener;
  VideoTrack? _localVideoTrack;
  VideoTrack? _remoteVideoTrack;
  bool _isLivekitConnected = false;
  bool _isCameraLoading = false;
  ConnectionQuality _localConnectionQuality = ConnectionQuality.unknown;
  ConnectionQuality _remoteConnectionQuality = ConnectionQuality.unknown;

  // Mushaf Talaqqi, Papan Tulis & Modul PDF Mode
  bool _isMushafOpen = false;
  TalaqqiCanvasMode _canvasMode = TalaqqiCanvasMode.mushaf;
  int _currentSurahNumber = 1;
  String _currentSurahName = 'Al-Fatihah';
  List<QuranAyatItem> _currentVerses = [];
  bool _isLoadingVerses = false;

  // Dokumen Kitab / Modul PDF Interaktif
  List<SessionPdfItem> _sessionPdfs = [];
  SessionPdfItem? _activePdf;
  PdfSyncState _pdfSyncState = const PdfSyncState();

  // Alat Anotasi Interaktif Ter-normalisasi (Pena, Stabilo, Laser Pointer, Penghapus)
  List<DrawingStroke> _drawingStrokes = [];
  DrawingStroke? _currentDrawingStroke;
  AnnotationToolType _activeAnnotationTool = AnnotationToolType.pen;
  Color _activeAnnotationColor = const Color(0xFFF59E0B);
  bool _isDrawingActive = false; // Default false agar pengguna bisa leluasa scroll & baca Quran tanpa terhalang
  bool _isStrokesVisible = true;

  // Virtual Laser Pointer Real-Time State
  LaserPointerData? _activeLaserData;
  final ValueNotifier<int> _canvasUpdateNotifier = ValueNotifier<int>(0);
  Timer? _laserFadeTimer;
  int _lastLaserBroadcastTime = 0;

  // Scroll Controller & Multi-Device Deterministic Virtual Coordinate System
  final ScrollController _mushafScrollController = ScrollController();
  double _mushafFontSizeMultiplier = 1.0;
  List<double> _cachedVirtualAyahHeights = [];
  List<double> _cachedCumulativePhysicalHeights = [];
  double _lastMeasuredCardWidth = 0.0;
  double _lastMeasuredFontMultiplier = 1.0;

  // Live Timer & Realtime Binding
  final ValueNotifier<int> _sessionSecondsNotifier = ValueNotifier<int>(0);
  Timer? _timer;
  Timer? _heartbeatTimer;
  Timer? _teacherWatchdogTimer;
  int _lastTeacherHeartbeatReceivedTime = 0;
  StreamSubscription<Map<String, dynamic>>? _realtimeSubscription;
  String _effectiveOrgId = '';
  late String _effectiveClassType;

  @override
  void initState() {
    super.initState();
    PipHelper.setupAutoPip();
    PipHelper.setupBackgroundService();
    _effectiveClassType = widget.classType;
    _effectiveOrgId = (widget.orgId != null && widget.orgId!.trim().isNotEmpty)
        ? widget.orgId!.trim()
        : '';
    if (widget.isGuru) {
      if (widget.roomName != null &&
          widget.roomName!.isNotEmpty &&
          !widget.roomName!.endsWith('_closed') &&
          !widget.roomName!.contains('_room')) {
        _effectiveRoomName = widget.roomName!;
      }
      // Jangan buat UUID baru di sini. Room live yang sudah ada akan diambil
      // lewat _ensurePrivateSessionRoom agar Keluar Sementara tidak membuka sesi baru.
    } else {
      if (widget.roomName != null && widget.roomName!.isNotEmpty && !widget.roomName!.endsWith('_closed')) {
        _effectiveRoomName = widget.roomName!;
      } else {
        _effectiveRoomName = 'private_${_effectiveOrgId.isNotEmpty ? _effectiveOrgId : "room"}';
      }
    }
    _mushafScrollController.addListener(_onMushafScroll);
    _remoteGuruName = widget.guruName;
    _remoteSantriName = widget.santriName;

    if (widget.initialPdfs != null && widget.initialPdfs!.isNotEmpty) {
      // Simpan daftar PDF ke session — tapi JANGAN auto-buka dan JANGAN set _activePdf.
      // _activePdf yang non-null akan ikut terkirim di teacher init ke Supabase DB
      // sebagai activePdfUrl, yang kemudian memicu murid auto-open PDF saat join.
      // PDF menjadi aktif hanya ketika Guru eksplisit pilih dari Alat Ajar.
      _sessionPdfs = List.from(widget.initialPdfs!);
      // _activePdf tetap null
      // _isMushafOpen dan _canvasMode tetap default (false / mushaf)
    }

    _startTimer();
    if (widget.isGuru || widget.initialPdfs == null || widget.initialPdfs!.isEmpty) {
      _loadSurahVerses(1, broadcast: false);
    }
    _initTalaqqiSessionBinding();
    _initLiveKitSFU();
    if (!widget.isGuru) {
      _startTeacherWatchdog();
    }
  }

  @override
  void dispose() {
    PipHelper.stopBackgroundService();
    _mushafScrollController.dispose();
    _scrollDebounceTimer?.cancel();
    _laserFadeTimer?.cancel();
    _timer?.cancel();
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _teacherWatchdogTimer?.cancel();
    _privateOccupancyUnlockTimer?.cancel();
    if (widget.isGuru) {
      if (_isEndingSessionForAll) {
        SupabaseService.untrackTeacherPresence(_effectiveOrgId);
        _broadcastLivekitData({
          '_event': 'session_ended',
          'is_live': false,
        });
      }
    } else {
      SupabaseService.untrackStudentPresence(_effectiveOrgId);
      _broadcastLivekitData({
        '_event': 'student_interaction',
        'action': 'leave',
        'santri_name': widget.santriName,
      });
      if (widget.classType == 'private') {
        unawaited(
          SupabaseService.updateSessionOccupied(
            orgId: _effectiveOrgId,
            isOccupied: false,
            studentName: '',
          ).timeout(const Duration(seconds: 4), onTimeout: () {}),
        );
      }
      unawaited(
        SupabaseService.sendStudentInteraction(
          orgId: _effectiveOrgId,
          santriName: widget.santriName,
          handRaised: false,
          isLeave: true,
        ).timeout(const Duration(seconds: 4), onTimeout: () {}),
      );
    }

    _realtimeSubscription?.cancel();
    _livekitListener?.dispose();
    _livekitRoom?.disconnect();
    _livekitRoom?.dispose();
    _sessionSecondsNotifier.dispose();

    super.dispose();
  }

  int _lastScrollBroadcastTime = 0;
  int _lastSupabaseScrollTime = 0;
  Timer? _scrollDebounceTimer;

  // --- Handlers Anotasi Guru (Pena, Stabilo, Penghapus, Undo, Clear) ---
  int _lastStrokeBroadcastTime = 0;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _confirmEndCall();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF050811),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ================================================================
              // 1. TAMPILAN UTAMA GURU / STAGE (KAMERA ATAU AVATAR GURU / MUSHAF / PDF)
              // Mode Immersive: Ketuk panggung untuk toggle kontrol ala Zoom/Meet
              // ================================================================
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleControlsVisibility,
                  child: _buildTeacherMainStage(context),
                ),
              ),

              // ================================================================
              // 2. TOP STATUS BAR (ANIMATED SLIDE & OPACITY ALA ZOOM / GOOGLE MEET)
              // ================================================================
              Positioned(
                top: 14,
                left: 0,
                right: 0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  offset: _areControlsVisible ? Offset.zero : const Offset(0, -1.2),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: _areControlsVisible ? 1.0 : 0.0,
                    child: IgnorePointer(
                      ignoring: !_areControlsVisible,
                      child: ResponsiveContentContainer(
                        maxContentWidth: 720,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildTopHeader(context),
                      ),
                    ),
                  ),
                ),
              ),

              // ================================================================
              // 3. BOTTOM CONTROL DOCK (ANIMATED SLIDE & OPACITY ALA ZOOM / GOOGLE MEET)
              // ================================================================
              Positioned(
                bottom: (MediaQuery.of(context).orientation == Orientation.landscape &&
                        MediaQuery.of(context).size.height < 560)
                    ? 8
                    : 16,
                left: 0,
                right: 0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  offset: _areControlsVisible ? Offset.zero : const Offset(0, 1.2),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: _areControlsVisible ? 1.0 : 0.0,
                    child: IgnorePointer(
                      ignoring: !_areControlsVisible,
                      child: ResponsiveContentContainer(
                        maxContentWidth: 620,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: _buildCallControls(context),
                      ),
                    ),
                  ),
                ),
              ),

              // ================================================================
              // 4. FLOATING NETWORK & RECONNECTING STATUS BANNER
              // ================================================================
              if (_isLocalReconnecting || _isTeacherReconnecting || _isTeacherTemporaryAway)
                Positioned(
                  top: 66,
                  left: 16,
                  right: 16,
                  child: Center(
                    child: _buildNetworkStatusBanner(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // MULTI-PARTICIPANT & HALAQOH SPOTLIGHT ROLE RESOLVERS
  // ============================================================================

  /// Mendapatkan VideoTrack LiveKit SFU yang akurat untuk Guru atau Santri aktif
  VideoTrack? _getVideoTrackForRole({required bool isTeacher}) {
    VideoTrack? getLocalVideoTrack() {
      if (!_isCameraOn) return null;
      if (_localVideoTrack != null) return _localVideoTrack;
      if (_livekitRoom != null && _livekitRoom!.localParticipant != null) {
        for (final pub in _livekitRoom!.localParticipant!.videoTrackPublications) {
          if (pub.track != null && pub.track is VideoTrack) {
            return pub.track as VideoTrack;
          }
        }
      }
      return null;
    }

    if (isTeacher) {
      if (widget.isGuru) {
        return getLocalVideoTrack();
      } else {
        // Santri mencari VideoTrack milik Ustadz (Guru)
        if (!_isRemoteGuruCameraOn) return null;
        if (_livekitRoom != null) {
          for (final p in _livekitRoom!.remoteParticipants.values) {
            final isGuruParticipant = p.identity.startsWith('guru') ||
                (!p.identity.startsWith('santri')) ||
                (_livekitRoom!.remoteParticipants.length == 1 && !widget.isGuru);
            if (isGuruParticipant) {
              for (final pub in p.videoTrackPublications) {
                if (pub.track != null && pub.track is VideoTrack) {
                  return pub.track as VideoTrack;
                }
              }
            }
          }
        }
        return _isRemoteGuruCameraOn ? _remoteVideoTrack : null;
      }
    } else {
      // Santri / Qari' yang sedang tilawah (Active Reciter)
      if (widget.classType == 'private') {
        if (!widget.isGuru) {
          return getLocalVideoTrack();
        } else {
          // Ustadz mencari video santri di sesi privat
          if (!_isRemoteSantriCameraOn) return null;
          if (_livekitRoom != null) {
            for (final p in _livekitRoom!.remoteParticipants.values) {
              if (p.identity.startsWith('santri')) {
                for (final pub in p.videoTrackPublications) {
                  if (pub.track != null && pub.track is VideoTrack) {
                    return pub.track as VideoTrack;
                  }
                }
              }
            }
          }
          return _isRemoteSantriCameraOn ? _remoteVideoTrack : null;
        }
      } else {
        // Mode Halaqoh Multi-Peserta
        if (_spotlightedStudentId == null && _spotlightedStudentName == null) {
          return null;
        }

        // Jika user saat ini adalah santri yang sedang dipanggil / tilawah
        if (!widget.isGuru && _isSpotlightedByTeacher) {
          return getLocalVideoTrack();
        }

        // Cek apakah santri yang sedang dipanggil menyalakan kamera
        final targetKey = _normalizeParticipantKey(_spotlightedStudentId ?? _spotlightedStudentName ?? '');
        final targetNameKey = _normalizeParticipantKey(_spotlightedStudentName ?? '');
        final spotlightedParticipant = _halaqohRoster[targetKey];
        final isSpotlightedCamOn = spotlightedParticipant?.isCameraOn ?? _isRemoteSantriCameraOn;
        if (!isSpotlightedCamOn) return null;

        // Jika user adalah Guru ATAU Santri lain yang sedang menyimak:
        // Cari video track dari remote participant yang sedang dipanggil
        if (_livekitRoom != null) {
          // 1. Cek kecocokan identitas / nama target
          for (final p in _livekitRoom!.remoteParticipants.values) {
            final pIdent = _normalizeParticipantKey(p.identity);
            final pName = _normalizeParticipantKey(p.name);

            final isTarget = (targetKey.isNotEmpty && (pIdent == targetKey || pIdent.contains(targetKey))) ||
                (targetNameKey.isNotEmpty && (pName == targetNameKey || pIdent.contains(targetNameKey) || pName.contains(targetNameKey)));

            if (isTarget) {
              for (final pub in p.videoTrackPublications) {
                if (pub.track != null && pub.track is VideoTrack) {
                  return pub.track as VideoTrack;
                }
              }
            }
          }

          // 2. Fallback: jika ada remote santri yang memiliki video track aktif
          for (final p in _livekitRoom!.remoteParticipants.values) {
            if (p.identity.startsWith('santri')) {
              for (final pub in p.videoTrackPublications) {
                if (pub.track != null && pub.track is VideoTrack) {
                  return pub.track as VideoTrack;
                }
              }
            }
          }
        }
        return _remoteVideoTrack;
      }
    }
  }
}

/// CustomPainter untuk Pola Grid Papan Tulis Digital
class _WhiteboardGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1.0;

    const spacing = 28.0;

    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 0.9, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

