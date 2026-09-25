import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:uuid/uuid.dart';
import 'package:livekit_client/livekit_client.dart';
import '../../../core/services/livekit_service.dart';
import '../../../core/services/pdf_storage_service.dart';
import '../../../core/services/quran_data_service.dart';
import '../../../core/services/server_routing_service.dart';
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
import '../../../core/utils/pip_helper.dart';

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

  void _toggleControlsVisibility() {
    _onUserInteracted();
    setState(() {
      _areControlsVisible = !_areControlsVisible;
    });
  }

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

  String _normalizeParticipantKey(String rawIdOrName) {
    var key = rawIdOrName.trim().toLowerCase();
    if (key.startsWith('santri_')) {
      key = key.substring(7);
    }
    return key.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  void _upsertHalaqohParticipant({
    required String rawId,
    required String name,
    DateTime? joinedAt,
    bool? isHandRaised,
    bool? isMicOn,
    bool? isCameraOn,
    bool? isSpotlighted,
    bool isOnline = true,
    ConnectionQuality? connectionQuality,
  }) {
    final key = _normalizeParticipantKey(rawId.isNotEmpty ? rawId : name);
    if (key.isEmpty) return;

    final displayName = name.trim().isNotEmpty && name.trim().toLowerCase() != 'santri'
        ? name.trim()
        : (rawId.trim().isNotEmpty ? rawId.trim() : 'Santri');

    if (_halaqohRoster.containsKey(key)) {
      final p = _halaqohRoster[key]!;
      p.isOnline = isOnline;
      if (displayName.isNotEmpty && (p.name.isEmpty || p.name == 'Santri')) {
        p.name = displayName;
      }
      if (isHandRaised != null) p.isHandRaised = isHandRaised;
      if (isMicOn != null) p.isMicOn = isMicOn;
      if (isCameraOn != null) p.isCameraOn = isCameraOn;
      if (isSpotlighted != null) p.isSpotlighted = isSpotlighted;
      if (connectionQuality != null) p.connectionQuality = connectionQuality;
    } else {
      _halaqohRoster[key] = HalaqohParticipant(
        id: key,
        name: displayName.isNotEmpty ? displayName : 'Santri',
        joinedAt: joinedAt ?? DateTime.now(),
        isHandRaised: isHandRaised ?? false,
        isMicOn: isMicOn ?? false,
        isCameraOn: isCameraOn ?? false,
        isSpotlighted: isSpotlighted ?? (_spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == key),
        isOnline: isOnline,
        connectionQuality: connectionQuality ?? ConnectionQuality.unknown,
      );
    }
  }

  void _removeHalaqohParticipant(String rawIdOrName) {
    final key = _normalizeParticipantKey(rawIdOrName);
    if (key.isEmpty) return;
    _halaqohRoster.remove(key);
    _halaqohRoster.removeWhere((k, v) => _normalizeParticipantKey(v.name) == key || _normalizeParticipantKey(v.id) == key);
  }

  Timer? _privateOccupancyUnlockTimer;

  bool _hasLivekitRemoteSantri() {
    return _livekitRoom?.remoteParticipants.values.any((p) => p.identity.startsWith('santri')) ?? false;
  }

  String _privatePresentSantriName() {
    if (_remoteSantriName.trim().isNotEmpty && _remoteSantriName.trim().toLowerCase() != 'santri') {
      return _remoteSantriName.trim();
    }
    for (final p in _halaqohRoster.values) {
      if (p.isOnline && p.name.trim().isNotEmpty) return p.name.trim();
    }
    final livekitSantri = _livekitRoom?.remoteParticipants.values.where((p) => p.identity.startsWith('santri'));
    if (livekitSantri != null && livekitSantri.isNotEmpty) {
      final n = livekitSantri.first.name.trim();
      if (n.isNotEmpty) return n;
    }
    return _remoteSantriName.trim();
  }

  bool _isPrivateSantriPresent() =>
      _isRemoteSantriOnline ||
      _hasLivekitRemoteSantri() ||
      (_privateOccupancyUnlockTimer?.isActive ?? false);

  void _setPrivateOccupied(bool occupied, {String studentName = ''}) {
    if (widget.classType != 'private' || _effectiveOrgId.isEmpty) return;
    unawaited(
      SupabaseService.updateSessionOccupied(
        orgId: _effectiveOrgId,
        isOccupied: occupied,
        studentName: occupied
            ? (studentName.trim().isNotEmpty ? studentName.trim() : _privatePresentSantriName())
            : '',
      ).timeout(const Duration(seconds: 4), onTimeout: () {}),
    );
  }

  void _markPrivateSantriPresent({required String rawId, required String name}) {
    _privateOccupancyUnlockTimer?.cancel();
    _isRemoteSantriOnline = true;
    if (name.trim().isNotEmpty) {
      _remoteSantriName = name.trim();
    }
    _upsertHalaqohParticipant(rawId: rawId, name: name, isOnline: true);
    _setPrivateOccupied(true, studentName: name);
  }

  void _clearPrivateSantriLocally() {
    _isRemoteSantriOnline = false;
    _isRemoteSantriCameraOn = false;
    _isRemoteSantriHandRaised = false;
    _isRemoteSantriMicOn = false;
    _remoteVideoTrack = null;
  }

  void _schedulePrivateUnlockIfEmpty() {
    if (widget.classType != 'private' || !widget.isGuru) return;
    _privateOccupancyUnlockTimer?.cancel();
    _privateOccupancyUnlockTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted || _isEndingSessionForAll) return;
      if (_hasLivekitRemoteSantri()) {
        _isRemoteSantriOnline = true;
        _setPrivateOccupied(true);
        return;
      }
      if (mounted) {
        setState(_clearPrivateSantriLocally);
      } else {
        _clearPrivateSantriLocally();
      }
      _setPrivateOccupied(false);
    });
  }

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

  Future<void> _adoptExistingPrivateSantri(Room room) async {
    if (!widget.isGuru || widget.classType != 'private') return;
    var found = false;
    for (final p in room.remoteParticipants.values) {
      if (!p.identity.startsWith('santri')) continue;
      found = true;
      final sName = p.name.isNotEmpty ? p.name : 'Santri';
      _markPrivateSantriPresent(rawId: p.identity, name: sName);
      for (final pub in [...p.videoTrackPublications, ...p.audioTrackPublications]) {
        try {
          if (!pub.subscribed) {
            await pub.subscribe();
          }
        } catch (_) {}
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      for (final pub in p.videoTrackPublications) {
        if (pub.track is VideoTrack) {
          _remoteVideoTrack = pub.track as VideoTrack;
          _isRemoteSantriCameraOn = true;
        }
      }
    }
    if (found && mounted) {
      setState(() {
        _isRemoteSantriOnline = true;
      });
      _setPrivateOccupied(true, studentName: _privatePresentSantriName());
    }
  }

  Future<void> _republishLocalStudentMedia() async {
    if (widget.isGuru || _livekitRoom?.localParticipant == null) return;
    try {
      if (_isMicOn) {
        try {
          await _livekitRoom!.localParticipant!.setMicrophoneEnabled(false);
        } catch (_) {}
        await _livekitRoom!.localParticipant!.setMicrophoneEnabled(true);
      }
      if (_isCameraOn) {
        try {
          await _livekitRoom!.localParticipant!.setCameraEnabled(false);
        } catch (_) {}
        await _livekitRoom!.localParticipant!.setCameraEnabled(true);
        VideoTrack? vTrack;
        for (final pub in _livekitRoom!.localParticipant!.videoTrackPublications) {
          if (pub.track is VideoTrack) {
            vTrack = pub.track as VideoTrack;
            break;
          }
        }
        if (mounted && vTrack != null) {
          setState(() => _localVideoTrack = vTrack);
        }
      }
    } catch (e) {
      debugPrint('[Wasl] Republish student media error: $e');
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
  static const double kVirtualMushafWidth = 420.0;
  static const double kVirtualHorizontalPadding = 18.0;
  static const double kVirtualVerticalPadding = 14.0;
  static const double kVirtualTextWidth = kVirtualMushafWidth - (kVirtualHorizontalPadding * 2); // 384.0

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

  void _startTeacherWatchdog() {
    _teacherWatchdogTimer?.cancel();
    _teacherWatchdogTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || widget.isGuru) return;
      if (_lastTeacherHeartbeatReceivedTime == 0) return;
      if (_isEndingSessionForAll || _isTeacherTemporaryAway) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      final diff = now - _lastTeacherHeartbeatReceivedTime;

      // Jika tidak ada detak sinyal dari Ustadz lebih dari 15 detik
      if (diff > 15000) {
        if (!_isTeacherReconnecting) {
          setState(() {
            _isRemoteGuruLive = false;
            _isRemoteGuruCameraOn = false;
            _remoteVideoTrack = null;
            _isTeacherReconnecting = true;
            _teacherDisconnectedSeconds = (diff / 1000).floor();
          });
          _reconnectTimer?.cancel();
          _reconnectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
            if (mounted) {
              setState(() => _teacherDisconnectedSeconds++);
            } else {
              timer.cancel();
            }
          });
        }
      } else if (_isTeacherReconnecting) {
        setState(() {
          _isTeacherReconnecting = false;
          _isRemoteGuruLive = true;
        });
        _reconnectTimer?.cancel();
        _teacherDisconnectedSeconds = 0;
      }
    });
  }

  void _recordTeacherHeartbeat() {
    _lastTeacherHeartbeatReceivedTime = DateTime.now().millisecondsSinceEpoch;
    // Hanya panggil setState jika state benar-benar berubah, agar tidak memicu
    // rebuild widget tree yang menyebabkan flicker pada VideoTrackRenderer.
    if (mounted && (_isTeacherReconnecting || !_isRemoteGuruLive)) {
      final wasReconnecting = _isTeacherReconnecting;
      final wasLive = _isRemoteGuruLive;
      _isTeacherReconnecting = false;
      _isRemoteGuruLive = true;
      _reconnectTimer?.cancel();
      _teacherDisconnectedSeconds = 0;
      if (wasReconnecting || !wasLive) {
        setState(() {});
      }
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

  /// Menghitung tinggi virtual dan kumulatif fisik kartu ayat secara 100% deterministik
  /// berbasis koordinat kanvas virtual 420px yang identik di tablet maupun HP
  void _recalculateAyahHeights(double cardWidth) {
    if (_currentVerses.isEmpty || cardWidth <= 0) return;
    if (_lastMeasuredCardWidth == cardWidth &&
        _lastMeasuredFontMultiplier == _mushafFontSizeMultiplier &&
        _cachedVirtualAyahHeights.length == _currentVerses.length) {
      return;
    }
    _lastMeasuredCardWidth = cardWidth;
    _lastMeasuredFontMultiplier = _mushafFontSizeMultiplier;

    final scale = cardWidth / kVirtualMushafWidth;
    final virtualFontSize = 27.0 * _mushafFontSizeMultiplier;

    final vHeights = <double>[];
    final cumulative = <double>[];
    double totalPhysical = 10.0; // Top padding ListView

    for (int i = 0; i < _currentVerses.length; i++) {
      final text = _currentVerses[i].teksArab;
      final textPainter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'UthmanicNeo',
            fontSize: virtualFontSize,
            height: 2.3,
            letterSpacing: 0,
          ),
        ),
        strutStyle: StrutStyle(
          fontFamily: 'UthmanicNeo',
          fontSize: virtualFontSize,
          height: 2.3,
          forceStrutHeight: true,
        ),
        textScaler: TextScaler.noScaling,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.right,
      )..layout(maxWidth: kVirtualTextWidth);

      final vCardHeight = textPainter.height + (kVirtualVerticalPadding * 2);
      vHeights.add(vCardHeight);

      cumulative.add(totalPhysical);
      final physicalHeight = vCardHeight * scale;
      totalPhysical += physicalHeight + 12.0; // 12.0 margin bottom
    }

    _cachedVirtualAyahHeights = vHeights;
    _cachedCumulativePhysicalHeights = cumulative;
  }

  int _lastScrollBroadcastTime = 0;
  int _lastSupabaseScrollTime = 0;
  Timer? _scrollDebounceTimer;

  void _onMushafScroll() {
    if (!widget.isGuru || !_mushafScrollController.hasClients || _cachedCumulativePhysicalHeights.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final currentScroll = _mushafScrollController.offset;
    final scale = _lastMeasuredCardWidth > 0 ? (_lastMeasuredCardWidth / kVirtualMushafWidth) : 1.0;

    // Cari indeks ayat teratas yang sedang aktif dilihat Guru
    int topIndex = 0;
    for (int i = 0; i < _cachedCumulativePhysicalHeights.length; i++) {
      if (currentScroll >= _cachedCumulativePhysicalHeights[i]) {
        topIndex = i;
      } else {
        break;
      }
    }

    final ayahTop = _cachedCumulativePhysicalHeights[topIndex];
    final physicalHeight = (_cachedVirtualAyahHeights[topIndex] * scale) + 12.0;
    final offsetInAyah = (currentScroll - ayahTop).clamp(0.0, physicalHeight);
    final fractionInAyah = physicalHeight > 0 ? (offsetInAyah / physicalHeight).clamp(0.0, 1.0) : 0.0;

    void sendLivekitScroll() {
      if (!mounted) return;
      _broadcastLivekitData({
        '_event': 'mushaf_scroll',
        'top_ayah_index': topIndex,
        'fraction_in_ayah': fractionInAyah,
        'surah_number': _currentSurahNumber,
        'scroll_offset': currentScroll,
      });
    }

    void sendSupabaseScroll() {
      if (!mounted) return;
      SupabaseService.syncMushafScroll(
        orgId: _effectiveOrgId,
        scrollPercent: topIndex.toDouble(),
        scrollOffset: currentScroll,
        topAyahIndex: topIndex,
        fractionInAyah: fractionInAyah,
        surahNumber: _currentSurahNumber,
      );
    }

    if (now - _lastScrollBroadcastTime > 35) {
      _lastScrollBroadcastTime = now;
      sendLivekitScroll();
    }

    if (now - _lastSupabaseScrollTime > 250) {
      _lastSupabaseScrollTime = now;
      sendSupabaseScroll();
    }

    _scrollDebounceTimer?.cancel();
    _scrollDebounceTimer = Timer(const Duration(milliseconds: 100), () {
      sendLivekitScroll();
      sendSupabaseScroll();
    });
  }

  void _updateMushafFontSize(double newMultiplier) {
    _onUserInteracted();
    setState(() {
      _mushafFontSizeMultiplier = newMultiplier;
      _lastMeasuredFontMultiplier = 0.0; // Force recalculate
    });
    if (widget.isGuru) {
      SupabaseService.syncMushafState(
        orgId: _effectiveOrgId,
        surahNumber: _currentSurahNumber,
        surahName: _currentSurahName,
        isMushafOpen: _isMushafOpen,
        fontMultiplier: _mushafFontSizeMultiplier,
      );
      _broadcastLivekitData({
        '_event': 'mushaf_sync',
        'current_surah_number': _currentSurahNumber,
        'current_surah_name': _currentSurahName,
        'is_mushaf_open': _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
        'font_multiplier': _mushafFontSizeMultiplier,
      });
    }
  }

  void _applyMushafSync(Map<String, dynamic> data) async {
    if (!mounted || widget.isGuru) return;
    final isMushaf = data['is_mushaf_open'] as bool?;
    final fontMult = (data['font_multiplier'] as num?)?.toDouble();
    final surahNum = (data['current_surah_number'] != null
        ? int.tryParse(data['current_surah_number'].toString())
        : null);

    bool shouldSetState = false;

    if (fontMult != null && fontMult >= 0.8 && fontMult <= 1.8 && fontMult != _mushafFontSizeMultiplier) {
      _mushafFontSizeMultiplier = fontMult;
      _lastMeasuredFontMultiplier = 0.0; // Force recalculate
      shouldSetState = true;
    }

    if (isMushaf == true) {
      if (surahNum != null && surahNum != _currentSurahNumber) {
        await _loadSurahVerses(surahNum, broadcast: false);
        shouldSetState = true;
      }
      if (!_isMushafOpen || _canvasMode != TalaqqiCanvasMode.mushaf) {
        _isMushafOpen = true;
        _canvasMode = TalaqqiCanvasMode.mushaf;
        shouldSetState = true;
      }
    } else if (isMushaf == false) {
      // HANYA tutup mode mushaf. PDF dan Whiteboard dikendalikan event mereka sendiri.
      // Jika kita tutup semua di sini, FLICKER terjadi:
      // Guru mode PDF kirim mushaf_sync(is_mushaf_open:false) → close PDF
      // → lalu pdf_sync tiba → open PDF = bolak-balik!
      if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf) {
        _isMushafOpen = false;
        shouldSetState = true;
      }
    }

    if (shouldSetState && mounted) {
      setState(() {});
    }
  }

  void _applyAnnotationSync(Map<String, dynamic> data) {
    if (!mounted || widget.isGuru) return;
    final action = data['annotation_action'] as String?;
    setState(() {
      if ((action == 'start_stroke' || action == 'update_stroke') && data['stroke'] != null) {
        _currentDrawingStroke = DrawingStroke.fromJson(Map<String, dynamic>.from(data['stroke']));
      } else if (action == 'add_stroke' && data['stroke'] != null) {
        final newStroke = DrawingStroke.fromJson(Map<String, dynamic>.from(data['stroke']));
        _drawingStrokes.removeWhere((s) => s.id == newStroke.id);
        _drawingStrokes.add(newStroke);
        _currentDrawingStroke = null;
      } else if (action == 'erase_stroke' && data['erased_id'] != null) {
        _drawingStrokes.removeWhere((s) => s.id == data['erased_id']);
      } else if (action == 'clear_all') {
        _drawingStrokes.clear();
        _currentDrawingStroke = null;
      } else if (action == 'full_sync' && data['all_strokes'] != null) {
        final list = (data['all_strokes'] as List<dynamic>)
            .map((s) => DrawingStroke.fromJson(Map<String, dynamic>.from(s)))
            .toList();
        _drawingStrokes = list;
        _currentDrawingStroke = null;
      }
    });
  }

  void _applyMushafScrollSync(Map<String, dynamic> data) {
    if (!mounted || widget.isGuru) return;
    if (!_mushafScrollController.hasClients) return;

    final topIndex = (data['top_ayah_index'] as num?)?.toInt();
    final fractionInAyah = (data['fraction_in_ayah'] as num?)?.toDouble() ?? 0.0;
    final surahNumber = (data['surah_number'] as num?)?.toInt();

    if (surahNumber != null && surahNumber != _currentSurahNumber) {
      return;
    }

    if (topIndex != null && _cachedCumulativePhysicalHeights.isNotEmpty) {
      final safeIndex = topIndex.clamp(0, _cachedCumulativePhysicalHeights.length - 1);
      final ayahTop = _cachedCumulativePhysicalHeights[safeIndex];
      final scale = _lastMeasuredCardWidth > 0 ? (_lastMeasuredCardWidth / kVirtualMushafWidth) : 1.0;
      final physicalHeight = (_cachedVirtualAyahHeights[safeIndex] * scale) + 12.0;
      final targetOffset = ayahTop + (fractionInAyah * physicalHeight);

      _mushafScrollController.jumpTo(targetOffset);
    } else {
      final offset = (data['scroll_offset'] as num?)?.toDouble();
      final percent = (data['scroll_percent'] as num?)?.toDouble();

      if (offset != null) {
        _mushafScrollController.jumpTo(offset);
      } else if (percent != null) {
        final max = _mushafScrollController.position.maxScrollExtent;
        if (max > 0) {
          _mushafScrollController.jumpTo(percent * max);
        }
      }
    }
  }



  Future<void> _initTalaqqiSessionBinding() async {
    final session = await SupabaseService.getLocalUserSession();
    String effectiveOrgId = (widget.orgId != null && widget.orgId!.trim().isNotEmpty)
        ? widget.orgId!.trim()
        : (session['orgId'] ?? '');

    if (effectiveOrgId.isEmpty || effectiveOrgId == 'default_org') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: ID Lembaga tidak valid. Harap login kembali.')),
        );
        Navigator.of(context).pop();
      }
      return;
    }
    _effectiveOrgId = effectiveOrgId;

    if (widget.isGuru) {
      await _ensurePrivateSessionRoom(_effectiveOrgId);
      // 1. Guru mendengarkan kehadiran & interaksi Santri secara real-time
      _realtimeSubscription?.cancel();
      _realtimeSubscription = SupabaseService.subscribeToTalaqqiSession(
        orgId: _effectiveOrgId,
        onSessionUpdate: (_) {},
        onMushafSync: (_) {},
        onStudentInteraction: (data) {
          if (mounted) {
            final action = data['action'] as String?;
            final isLeave = action == 'leave';
            final sId = (data['student_id'] ?? data['santri_name'] ?? 'santri').toString();
            final sName = (data['santri_name'] ?? 'Santri').toString();
            final sJoinedAt = data['joined_at'] != null
                ? (DateTime.tryParse(data['joined_at'].toString()) ?? DateTime.now())
                : DateTime.now();

            if (isLeave) {
              _privateOccupancyUnlockTimer?.cancel();
              setState(() {
                _removeHalaqohParticipant(sId.isNotEmpty ? sId : sName);
                if (_spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == _normalizeParticipantKey(sId.isNotEmpty ? sId : sName)) {
                  _spotlightedStudentId = null;
                  _spotlightedStudentName = null;
                }
                if (_halaqohRoster.isEmpty) {
                  _clearPrivateSantriLocally();
                }
              });
              if (widget.classType == 'private') {
                _setPrivateOccupied(false);
              } else if (!_isEndingSessionForAll) {
                SupabaseService.setTalaqqiSessionState(
                  orgId: _effectiveOrgId,
                  teacherName: widget.guruName,
                  roomName: _effectiveRoomName,
                  isLive: true,
                  classType: widget.classType,
                  halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
                  surahNumber: _currentSurahNumber,
                  surahName: _currentSurahName,
                  isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                  isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
                  canvasMode: _canvasMode.name,
                  activePdfUrl: _activePdf?.publicUrl,
                  activePdfName: _activePdf?.fileName,
                  activePdfId: _activePdf?.id,
                  fontMultiplier: _mushafFontSizeMultiplier,
                  activeStudentCount: _halaqohRoster.length,
                  activeStudentName: _spotlightedStudentName ?? '',
                  spotlightedStudentId: _spotlightedStudentId,
                  spotlightedStudentName: _spotlightedStudentName,
                );
              }
              return;
            }

            // Heartbeat santri yang sudah keluar tidak boleh menghidupkan kunci ruang private.
            if (action == 'heartbeat' && !_isPrivateSantriPresent()) {
              return;
            }

            final participantKey = _normalizeParticipantKey(sId.isNotEmpty ? sId : sName);
            if (sName.isNotEmpty && sName.trim().isNotEmpty) {
              final wasOnline = _isRemoteSantriOnline;
              setState(() {
                _upsertHalaqohParticipant(
                  rawId: sId,
                  name: sName,
                  joinedAt: sJoinedAt,
                  isHandRaised: data.containsKey('hand_raised') ? data['hand_raised'] == true : null,
                  isMicOn: data.containsKey('student_mic_on') ? data['student_mic_on'] == true : null,
                  isCameraOn: data.containsKey('student_camera_on') ? data['student_camera_on'] == true : null,
                  isSpotlighted: _spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == participantKey,
                  isOnline: true,
                );

                _isRemoteSantriOnline = true;
                if (widget.classType == 'private' || (_spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == participantKey) || _spotlightedStudentId == null) {
                  _remoteSantriName = _spotlightedStudentName ?? sName;
                  if (data.containsKey('hand_raised')) {
                    _isRemoteSantriHandRaised = data['hand_raised'] == true;
                  }
                  if (data.containsKey('student_mic_on')) {
                    _isRemoteSantriMicOn = data['student_mic_on'] == true;
                  }
                  if (data.containsKey('student_camera_on')) {
                    _isRemoteSantriCameraOn = data['student_camera_on'] == true;
                  }
                }
              });

              // Respon balik ke Santri HANYA jika aksi adalah 'join' atau santri baru terhubung
              // (Mencegah Realtime Storm / Rate-limit Supabase pada detikan heartbeat rutin)
              final isJoinAction = action == 'join' || !wasOnline;
              if (!_isEndingSessionForAll && isJoinAction) {
                SupabaseService.setTalaqqiSessionState(
                  orgId: _effectiveOrgId,
                  teacherName: widget.guruName,
                  roomName: _effectiveRoomName,
                  isLive: true,
                  classType: widget.classType,
                  halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
                  surahNumber: _currentSurahNumber,
                  surahName: _currentSurahName,
                  isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                  isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
                  canvasMode: _canvasMode.name,
                  activePdfUrl: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.publicUrl : null,
                  activePdfName: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.fileName : null,
                  activePdfId: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.id : null,
                  fontMultiplier: _mushafFontSizeMultiplier,
                  activeStudentCount: _effectiveClassType == 'halaqoh'
                      ? _halaqohRoster.length
                      : (_isPrivateSantriPresent() ? 1 : 0),
                  activeStudentName: _effectiveClassType == 'halaqoh'
                      ? (_spotlightedStudentName ?? '')
                      : (_isPrivateSantriPresent() ? _privatePresentSantriName() : ''),
                  spotlightedStudentId: _spotlightedStudentId,
                  spotlightedStudentName: _spotlightedStudentName,
                );

                // Kirimkan state mushaf & whiteboard hanya saat murid baru bergabung
                SupabaseService.syncMushafState(
                  orgId: _effectiveOrgId,
                  surahNumber: _currentSurahNumber,
                  surahName: _currentSurahName,
                  isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                  fontMultiplier: _mushafFontSizeMultiplier,
                );
                if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard) {
                  SupabaseService.syncWhiteboardState(
                    orgId: _effectiveOrgId,
                    isWhiteboard: true,
                  );
                }
              }
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf && _activePdf != null) {
                SupabaseService.syncPdfState(
                  orgId: _effectiveOrgId,
                  pdfState: _pdfSyncState.toJson(),
                );
              }
              if (_drawingStrokes.isNotEmpty) {
                SupabaseService.syncTalaqqiAnnotation(
                  orgId: _effectiveOrgId,
                  action: 'full_sync',
                  allStrokes: _drawingStrokes.map((s) => s.toJson()).toList(),
                );
              }

              _broadcastLivekitData({
                '_event': 'mushaf_sync',
                'current_surah_number': _currentSurahNumber,
                'current_surah_name': _currentSurahName,
                'is_mushaf_open': _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                'font_multiplier': _mushafFontSizeMultiplier,
              });
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard) {
                _broadcastLivekitData({
                  '_event': 'whiteboard_sync',
                  'is_whiteboard': true,
                });
              }
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf && _activePdf != null) {
                _broadcastLivekitData({
                  '_event': 'pdf_sync',
                  ..._pdfSyncState.toJson(),
                });
              }
              if (_drawingStrokes.isNotEmpty) {
                _broadcastLivekitData({
                  '_event': 'talaqqi_annotation',
                  'annotation_action': 'full_sync',
                  'all_strokes': _drawingStrokes.map((s) => s.toJson()).toList(),
                });
              }

              if (!wasOnline) {
                if (widget.classType == 'private') {
                  _markPrivateSantriPresent(rawId: sId, name: sName);
                }
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(Icons.person_add_alt_1_rounded, color: AppColors.brandMint, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '$_remoteSantriName telah bergabung ke ruang kelas.',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    backgroundColor: AppColors.brandDarkNavy,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    duration: const Duration(seconds: 3),
                  ),
                );
              }

              if (data['hand_raised'] == true) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(Icons.front_hand_rounded, color: AppColors.brandGold, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '✋ $_remoteSantriName meminta untuk mengulang / bertanya.',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    backgroundColor: const Color(0xFFD97706),
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    duration: const Duration(seconds: 4),
                  ),
                );
              }
            }
          }
        },
      );

      // 2. Publikasikan status Live Guru secara instan (<10ms)

      // Publikasikan status Live Guru
      await SupabaseService.setTalaqqiSessionState(
        orgId: _effectiveOrgId,
        teacherName: widget.guruName,
        roomName: _effectiveRoomName,
        isLive: true,
        isTemporaryAway: false,
        classType: _effectiveClassType,
        halaqohTitle: _effectiveClassType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
        teacherMicOn: _isMicOn,
        teacherCameraOn: _isCameraOn,
        surahNumber: _currentSurahNumber,
        surahName: _currentSurahName,
        isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
        isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
        canvasMode: _canvasMode.name,
        // KRITIS: Hanya kirim activePdfUrl jika benar-benar mode PDF aktif.
        // Jika null dikirim, DB akan clear field ini (cegah stale data lintas sesi).
        activePdfUrl: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.publicUrl : null,
        activePdfName: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.fileName : null,
        activePdfId: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.id : null,
        fontMultiplier: _mushafFontSizeMultiplier,
        activeStudentCount: _effectiveClassType == 'halaqoh'
            ? _halaqohRoster.length
            : (_isPrivateSantriPresent()
                ? 1
                : (_resumedStudentCount > 0 ? _resumedStudentCount : 0)),
        activeStudentName: _effectiveClassType == 'halaqoh'
            ? (_spotlightedStudentName ?? '')
            : (_isPrivateSantriPresent()
                ? _privatePresentSantriName()
                : _resumedStudentName),
      );

      // Daftarkan status Live Guru di Presence WebSocket secara instan
      await SupabaseService.trackTeacherPresence(
        orgId: _effectiveOrgId,
        teacherName: widget.guruName,
        classType: _effectiveClassType,
        roomName: _effectiveRoomName,
        halaqohTitle: _effectiveClassType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
      );

      if (_canvasMode == TalaqqiCanvasMode.pdf && _activePdf != null) {
        _broadcastPdfSync();
      }

      // 3. Heartbeat berkala Guru agar Santri yang baru masuk langsung tahu Guru Live
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
        if (!mounted || _isEndingSessionForAll) {
          timer.cancel();
          return;
        }
        SupabaseService.setTalaqqiSessionState(
          orgId: _effectiveOrgId,
          teacherName: widget.guruName,
          roomName: _effectiveRoomName,
          isLive: true,
          classType: _effectiveClassType,
          halaqohTitle: _effectiveClassType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
          teacherMicOn: _isMicOn,
          teacherCameraOn: _isCameraOn,
          surahNumber: _currentSurahNumber,
          surahName: _currentSurahName,
          isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
          isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
          canvasMode: _canvasMode.name,
          // KRITIS: Hanya kirim activePdfUrl saat mode PDF benar-benar aktif.
          activePdfUrl: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.publicUrl : null,
          activePdfName: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.fileName : null,
          activePdfId: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.id : null,
          fontMultiplier: _mushafFontSizeMultiplier,
          activeStudentCount: _effectiveClassType == 'halaqoh'
              ? _halaqohRoster.length
              : (_isPrivateSantriPresent() ? 1 : 0),
          activeStudentName: _effectiveClassType == 'halaqoh'
              ? (_spotlightedStudentName ?? '')
              : (_isPrivateSantriPresent() ? _privatePresentSantriName() : ''),
          spotlightedStudentId: _spotlightedStudentId,
          spotlightedStudentName: _spotlightedStudentName,
        );
      });
    } else {
      // 1. Ambil status sesi aktif jika Guru sudah ada di kelas
      final active = await SupabaseService.fetchActiveSession(_effectiveOrgId);
      if (active != null && mounted) {
        if (active['is_live'] == true) {
          setState(() {
            _isRemoteGuruLive = true;
          });
        }
        if (active['teacher_name'] != null && (active['teacher_name'] as String).isNotEmpty) {
          setState(() {
            _remoteGuruName = active['teacher_name'];
          });
        }
        if (active.containsKey('teacher_mic_on')) {
          setState(() {
            _isRemoteGuruMicOn = active['teacher_mic_on'] == true;
          });
        }
        if (active.containsKey('teacher_camera_on')) {
          setState(() {
            _isRemoteGuruCameraOn = active['teacher_camera_on'] == true;
            if (!_isRemoteGuruCameraOn) {
              _remoteVideoTrack = null;
            }
          });
        }
        final surahNum = (active['current_surah_number'] != null
            ? int.tryParse(active['current_surah_number'].toString())
            : null);
        final fontMult = (active['font_multiplier'] as num?)?.toDouble();

        if (fontMult != null && fontMult >= 0.8 && fontMult <= 1.8) {
          setState(() {
            _mushafFontSizeMultiplier = fontMult;
            _lastMeasuredFontMultiplier = 0.0; // Force recalculate
          });
        }

        // KRITIS: Hanya picu PDF sync jika canvas_mode eksplisit 'pdf'.
        // Jangan pernah picu dari active_pdf_url saja — bisa jadi data stale
        // dari sesi sebelumnya yang tersimpan di DB dan belum di-clear.
        if (active['canvas_mode'] == 'pdf') {
          _applyPdfSync(active);
        } else if (active['is_whiteboard'] == true || active['canvas_mode'] == 'whiteboard') {
          setState(() {
            _isMushafOpen = true;
            _canvasMode = TalaqqiCanvasMode.whiteboard;
          });
        } else {
          // PENTING: Untuk Santri, JANGAN pernah buka Mushaf dari fetchActiveSession!
          // Data DB bisa STALE dari sesi sebelumnya di mana is_mushaf_open masih true.
          // Ini menyebabkan flicker "sekelabat" Mushaf muncul sebelum heartbeat Guru 
          // mengoreksinya. Santri hanya boleh membuka Mushaf dari event REALTIME 
          // (heartbeat session_update / mushaf_sync / LiveKit data channel).
          setState(() {
            _isMushafOpen = false;
            _canvasMode = TalaqqiCanvasMode.mushaf;
          });
        }

        if (surahNum != null && surahNum != _currentSurahNumber) {
          await _loadSurahVerses(surahNum, broadcast: false);
        }

        if (active.containsKey('spotlighted_student_id') && widget.classType == 'halaqoh') {
          final spotId = active['spotlighted_student_id'] as String?;
          final spotName = active['spotlighted_student_name'] as String?;
          final myKey = _normalizeParticipantKey(widget.santriName);
          setState(() {
            _spotlightedStudentId = (spotId != null && spotId.isNotEmpty) ? spotId : null;
            _spotlightedStudentName = (spotName != null && spotName.isNotEmpty) ? spotName : null;
            _isSpotlightedByTeacher = (_spotlightedStudentName != null &&
                    _normalizeParticipantKey(_spotlightedStudentName!) == myKey) ||
                (_spotlightedStudentId != null &&
                    _normalizeParticipantKey(_spotlightedStudentId!) == myKey);
          });
        }
      }

      // 2. Santri mendengarkan update Mushaf, Anotasi, & Papan Tulis Ustadz secara live
      _realtimeSubscription?.cancel();
      _realtimeSubscription = SupabaseService.subscribeToTalaqqiSession(
        orgId: _effectiveOrgId,
        onSessionUpdate: (data) {
          if (mounted) {
            final hasGuruInLivekit = _livekitRoom?.remoteParticipants.values.any(
                    (p) => p.identity.startsWith('guru') || (!widget.isGuru && _livekitRoom!.remoteParticipants.isNotEmpty)) ??
                false;

            final isLiveInPayload = data['is_live'] == true;
            if (isLiveInPayload || hasGuruInLivekit) {
              _recordTeacherHeartbeat();
            }

            final newTeacherName = (data['teacher_name'] as String?)?.isNotEmpty == true ? (data['teacher_name'] as String) : _remoteGuruName;
            final newIsLive = hasGuruInLivekit || isLiveInPayload;
            final newMicOn = data.containsKey('teacher_mic_on') ? data['teacher_mic_on'] == true : _isRemoteGuruMicOn;
            final newCamOn = data.containsKey('teacher_camera_on') ? data['teacher_camera_on'] == true : _isRemoteGuruCameraOn;

            // Normalisasi null vs empty string agar tidak menyebabkan setState spurious
            // yang memicu flicker kamera di sisi Santri saat heartbeat Guru
            String? newSpotId = _spotlightedStudentId;
            String? newSpotName = _spotlightedStudentName;
            
            // Fix Camera Flicker: Hanya Guru yang sinkronisasi spotlight dari Supabase.
            // Santri murni mengandalkan LiveKit Data Channel (WebRTC) yang real-time
            // untuk mencegah race-condition di mana Supabase mengirim state usang (null)
            // beberapa milidetik setelah LiveKit menyalakan kamera.
            if (widget.isGuru && widget.classType == 'halaqoh') {
              final spotIdRaw = data['spotlighted_student_id'];
              final spotNameRaw = data['spotlighted_student_name'];
              newSpotId = (spotIdRaw is String && spotIdRaw.trim().isNotEmpty) ? spotIdRaw.trim() : null;
              newSpotName = (spotNameRaw is String && spotNameRaw.trim().isNotEmpty) ? spotNameRaw.trim() : null;
            }

            if (_remoteGuruName != newTeacherName ||
                _isRemoteGuruLive != newIsLive ||
                _isRemoteGuruMicOn != newMicOn ||
                _isRemoteGuruCameraOn != newCamOn ||
                _spotlightedStudentId != newSpotId ||
                _spotlightedStudentName != newSpotName) {
              setState(() {
                final myKey = _normalizeParticipantKey(widget.santriName);
                _remoteGuruName = newTeacherName;
                _isRemoteGuruLive = newIsLive;
                _isRemoteGuruMicOn = newMicOn;
                _isRemoteGuruCameraOn = newCamOn;
                _spotlightedStudentId = newSpotId;
                _spotlightedStudentName = newSpotName;
                _isSpotlightedByTeacher = (_spotlightedStudentName != null &&
                        _normalizeParticipantKey(_spotlightedStudentName!) == myKey) ||
                    (_spotlightedStudentId != null &&
                        _normalizeParticipantKey(_spotlightedStudentId!) == myKey);
              });
            }

            // KRITIS: Hanya picu PDF sync jika canvas_mode eksplisit 'pdf'.
            // Jangan pernah picu dari active_pdf_url saja — bisa jadi data stale
            // dari heartbeat sebelumnya yang menyebabkan PDF re-open setelah ditutup.
            if (data['canvas_mode'] == 'pdf') {
              _applyPdfSync(data);
            } else if (data['is_whiteboard'] == true || data['canvas_mode'] == 'whiteboard') {
              if (!_isMushafOpen || _canvasMode != TalaqqiCanvasMode.whiteboard) {
                setState(() {
                  _isMushafOpen = true;
                  _canvasMode = TalaqqiCanvasMode.whiteboard;
                });
              }
            } else if (data['is_mushaf_open'] == true && data['canvas_mode'] != 'pdf') {
              _applyMushafSync(data);
            } else if (data['canvas_mode'] == 'mushaf') {
              // Guru kembali ke mode normal (tidak ada media terbuka).
              // canvas_mode 'mushaf' eksplisit dari Guru adalah sinyal pasti bahwa
              // tidak ada PDF / Whiteboard yang aktif. Tutup semua mode di sisi Murid.
              if (_isMushafOpen) {
                setState(() {
                  _isMushafOpen = false;
                  _canvasMode = TalaqqiCanvasMode.mushaf;
                });
              }
            }

            if (data['is_temporary_away'] == true) {
              setState(() {
                _isTeacherTemporaryAway = true;
                _isTeacherReconnecting = false;
              });
            } else if (data['is_live'] == true) {
              setState(() {
                _isTeacherTemporaryAway = false;
              });
            }

            if (data.containsKey('is_live') &&
                data['is_live'] == false &&
                !_isEndingSessionForAll &&
                !widget.isGuru &&
                !hasGuruInLivekit) {
              final endedRoom = (data['room_name'] ?? '').toString();
              _handleSessionEndedByTeacher(force: endedRoom.endsWith('_closed'));
            }
          }
        },
        onMushafSync: _applyMushafSync,
        onAnnotationSync: _applyAnnotationSync,
        onWhiteboardSync: (data) {
          if (mounted && !widget.isGuru) {
            final isWb = data['is_whiteboard'] == true;
            if (isWb && (!_isMushafOpen || _canvasMode != TalaqqiCanvasMode.whiteboard)) {
              setState(() {
                _canvasMode = TalaqqiCanvasMode.whiteboard;
                _isMushafOpen = true;
              });
            } else if (!isWb && _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard) {
              setState(() {
                _canvasMode = TalaqqiCanvasMode.mushaf;
                _isMushafOpen = false;
              });
            }
          }
        },
        onMushafScrollSync: _applyMushafScrollSync,
        onPdfSync: _applyPdfSync,
      );

      // 3. Santri mengirim sinyal kehadiran awal & broadcast join ke Ustadz
      final myStudentId = widget.santriName;
      await SupabaseService.sendStudentInteraction(
        orgId: _effectiveOrgId,
        santriName: widget.santriName,
        handRaised: _isHandRaised,
        micOn: _isMicOn,
        cameraOn: _isCameraOn,
        isJoin: true,
      );
      _broadcastLivekitData({
        '_event': 'student_interaction',
        'action': 'join',
        'student_id': myStudentId,
        'santri_name': widget.santriName,
        'joined_at': _myJoinTime.toIso8601String(),
        'hand_raised': _isHandRaised,
        'student_mic_on': _isMicOn,
        'student_camera_on': _isCameraOn,
      });

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
        if (!mounted || _isEndingSessionForAll) {
          timer.cancel();
          return;
        }
        SupabaseService.sendStudentInteraction(
          orgId: _effectiveOrgId,
          santriName: widget.santriName,
          handRaised: _isHandRaised,
          micOn: _isMicOn,
          cameraOn: _isCameraOn,
          isJoin: false,
        );
        _broadcastLivekitData({
          '_event': 'student_interaction',
          'action': 'heartbeat',
          'student_id': myStudentId,
          'santri_name': widget.santriName,
          'joined_at': _myJoinTime.toIso8601String(),
          'hand_raised': _isHandRaised,
          'student_mic_on': _isMicOn,
          'student_camera_on': _isCameraOn,
        });
      });
    }
  }

  Future<void> _loadSurahVerses(int surahNumber, {bool broadcast = true}) async {
    setState(() => _isLoadingVerses = true);
    final verses = await QuranDataService.getSurahVerses(surahNumber);
    final surahs = await QuranDataService.getSurahList();
    final surahInfo = surahs.firstWhere(
      (s) => s.number == surahNumber,
      orElse: () => QuranSurahHeader(
        number: surahNumber,
        nama: 'Surah $surahNumber',
        jumlahAyat: verses.length,
      ),
    );
    if (mounted) {
      setState(() {
        _cachedVirtualAyahHeights.clear();
        _cachedCumulativePhysicalHeights.clear();
        _lastMeasuredCardWidth = 0.0;
        _currentSurahNumber = surahNumber;
        _currentSurahName = surahInfo.nama;
        _currentVerses = verses;
        _isLoadingVerses = false;
      });

      if (_mushafScrollController.hasClients) {
        _mushafScrollController.jumpTo(0.0);
      }

      if (broadcast && widget.isGuru) {
        SupabaseService.syncMushafState(
          orgId: _effectiveOrgId,
          surahNumber: _currentSurahNumber,
          surahName: _currentSurahName,
          isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
          fontMultiplier: _mushafFontSizeMultiplier,
        );
        _broadcastLivekitData({
          '_event': 'mushaf_sync',
          'current_surah_number': _currentSurahNumber,
          'current_surah_name': _currentSurahName,
          'is_mushaf_open': _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
          'font_multiplier': _mushafFontSizeMultiplier,
        });
      }
    }
  }

  void _openMushafSelector() {
    _onUserInteracted();
    MushafSurahPickerSheet.show(
      context,
      currentSurahNumber: _currentSurahNumber,
      onSelectSurah: (selectedSurahNum) async {
        setState(() {
          _isMushafOpen = true;
          _canvasMode = TalaqqiCanvasMode.mushaf;
        });
        await _loadSurahVerses(selectedSurahNum);
        if (widget.isGuru) {
          SupabaseService.setTalaqqiSessionState(
            orgId: _effectiveOrgId,
            teacherName: widget.guruName,
            roomName: _effectiveRoomName,
            isLive: true,
            classType: widget.classType,
            halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
            surahNumber: _currentSurahNumber,
            surahName: _currentSurahName,
            isMushafOpen: true,
            isWhiteboard: false,
            canvasMode: 'mushaf',
            fontMultiplier: _mushafFontSizeMultiplier,
            activeStudentCount: _effectiveClassType == 'halaqoh'
                ? _halaqohRoster.length
                : (_isPrivateSantriPresent() ? 1 : 0),
            activeStudentName: _effectiveClassType == 'halaqoh'
                ? (_spotlightedStudentName ?? '')
                : (_isPrivateSantriPresent() ? _privatePresentSantriName() : ''),
            spotlightedStudentId: _spotlightedStudentId,
            spotlightedStudentName: _spotlightedStudentName,
          );
          SupabaseService.syncMushafState(
            orgId: _effectiveOrgId,
            surahNumber: _currentSurahNumber,
            surahName: _currentSurahName,
            isMushafOpen: true,
            fontMultiplier: _mushafFontSizeMultiplier,
          );
          SupabaseService.syncWhiteboardState(
            orgId: _effectiveOrgId,
            isWhiteboard: false,
          );
          _broadcastLivekitData({
            '_event': 'mushaf_sync',
            'current_surah_number': _currentSurahNumber,
            'current_surah_name': _currentSurahName,
            'is_mushaf_open': true,
            'font_multiplier': _mushafFontSizeMultiplier,
          });
          _broadcastLivekitData({
            '_event': 'whiteboard_sync',
            'is_whiteboard': false,
          });
        }
      },
    );
  }

  void _closeMushafOrWhiteboard() {
    _onUserInteracted();
    final wasPdfMode = _canvasMode == TalaqqiCanvasMode.pdf;
    setState(() {
      _isMushafOpen = false;
      _canvasMode = TalaqqiCanvasMode.mushaf;
      // KRITIS: Null-kan _activePdf agar heartbeat Guru tidak terus mengirim
      // activePdfUrl yang akan memicu _applyPdfSync di sisi Murid dan membuka
      // kembali PDF yang sudah ditutup.
      if (wasPdfMode) {
        _activePdf = null;
        _pdfSyncState = const PdfSyncState();
      }
    });
    if (widget.isGuru) {
      SupabaseService.setTalaqqiSessionState(
        orgId: _effectiveOrgId,
        teacherName: widget.guruName,
        roomName: _effectiveRoomName,
        isLive: true,
        classType: widget.classType,
        isMushafOpen: false,
        isWhiteboard: false,
        canvasMode: 'mushaf',
        // Tidak kirim activePdfUrl agar tidak memicu re-open di Murid
        activeStudentCount: _effectiveClassType == 'halaqoh'
            ? _halaqohRoster.length
            : (_isPrivateSantriPresent() ? 1 : 0),
        activeStudentName: _effectiveClassType == 'halaqoh'
            ? (_spotlightedStudentName ?? '')
            : (_isPrivateSantriPresent() ? _privatePresentSantriName() : ''),
        spotlightedStudentId: _spotlightedStudentId,
        spotlightedStudentName: _spotlightedStudentName,
      );
      SupabaseService.syncMushafState(
        orgId: _effectiveOrgId,
        surahNumber: _currentSurahNumber,
        surahName: _currentSurahName,
        isMushafOpen: false,
        fontMultiplier: _mushafFontSizeMultiplier,
      );
      SupabaseService.syncWhiteboardState(
        orgId: _effectiveOrgId,
        isWhiteboard: false,
      );
      // Broadcast event pdf_close eksplisit agar Murid langsung menutup PDF
      // melalui LiveKit data channel tanpa harus menunggu heartbeat Supabase.
      if (wasPdfMode) {
        _broadcastLivekitData({'_event': 'pdf_close'});
      }
      _broadcastLivekitData({
        '_event': 'mushaf_sync',
        'current_surah_number': _currentSurahNumber,
        'current_surah_name': _currentSurahName,
        'is_mushaf_open': false,
        'font_multiplier': _mushafFontSizeMultiplier,
      });
      _broadcastLivekitData({
        '_event': 'whiteboard_sync',
        'is_whiteboard': false,
      });
    }
  }

  void _setCanvasMode(TalaqqiCanvasMode mode) {
    _onUserInteracted();
    setState(() {
      _canvasMode = mode;
      _isMushafOpen = true;
    });
    if (widget.isGuru) {
      final isMushaf = mode == TalaqqiCanvasMode.mushaf;
      final isWb = mode == TalaqqiCanvasMode.whiteboard;
      final isPdf = mode == TalaqqiCanvasMode.pdf;

      SupabaseService.setTalaqqiSessionState(
        orgId: _effectiveOrgId,
        teacherName: widget.guruName,
        roomName: _effectiveRoomName,
        isLive: true,
        classType: widget.classType,
        halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
        surahNumber: _currentSurahNumber,
        surahName: _currentSurahName,
        isMushafOpen: isMushaf,
        isWhiteboard: isWb,
        canvasMode: mode.name,
        fontMultiplier: _mushafFontSizeMultiplier,
        activeStudentCount: _effectiveClassType == 'halaqoh'
            ? _halaqohRoster.length
            : (_isPrivateSantriPresent() ? 1 : 0),
        activeStudentName: _effectiveClassType == 'halaqoh'
            ? (_spotlightedStudentName ?? '')
            : (_isPrivateSantriPresent() ? _privatePresentSantriName() : ''),
        spotlightedStudentId: _spotlightedStudentId,
        spotlightedStudentName: _spotlightedStudentName,
      );

      if (isMushaf) {
        SupabaseService.syncMushafState(
          orgId: _effectiveOrgId,
          surahNumber: _currentSurahNumber,
          surahName: _currentSurahName,
          isMushafOpen: true,
          fontMultiplier: _mushafFontSizeMultiplier,
        );
        _broadcastLivekitData({
          '_event': 'mushaf_sync',
          'current_surah_number': _currentSurahNumber,
          'current_surah_name': _currentSurahName,
          'is_mushaf_open': true,
          'font_multiplier': _mushafFontSizeMultiplier,
        });
      } else if (isWb) {
        SupabaseService.syncWhiteboardState(
          orgId: _effectiveOrgId,
          isWhiteboard: true,
        );
        _broadcastLivekitData({
          '_event': 'whiteboard_sync',
          'is_whiteboard': true,
        });
      } else if (isPdf && _activePdf != null) {
        _broadcastPdfSync();
      }
    }
  }

  // --- Handlers Sinkronisasi Kitab / Dokumen PDF Interaktif ---
  void _applyPdfSync(Map<String, dynamic> data) {
    if (!mounted || widget.isGuru) return;
    final url = (data['url'] ?? data['active_pdf_url'] ?? '').toString().trim();
    final name = (data['name'] ?? data['active_pdf_name'] ?? '').toString().trim();
    final id = (data['id'] ?? data['active_pdf_id'] ?? '').toString().trim();
    final page = (data['page'] as num?)?.toInt() ?? (data['current_page'] as num?)?.toInt() ?? 1;
    final total = (data['total'] as num?)?.toInt() ?? (data['total_pages'] as num?)?.toInt() ?? 1;
    final zoom = (data['zoom'] as num?)?.toDouble() ?? (data['zoom_scale'] as num?)?.toDouble() ?? 1.0;
    final sx = (data['sx'] as num?)?.toDouble() ?? (data['scroll_ratio_x'] as num?)?.toDouble() ?? 0.0;
    final sy = (data['sy'] as num?)?.toDouble() ?? (data['scroll_ratio_y'] as num?)?.toDouble() ?? 0.0;

    final effectiveUrl = url.isNotEmpty ? url : (_activePdf?.publicUrl ?? '');
    final effectiveName = name.isNotEmpty ? name : (_activePdf?.fileName ?? 'Dokumen.pdf');
    final effectiveId = id.isNotEmpty ? id : (_activePdf?.id ?? 'pdf_active');

    final isDifferentPdf = _activePdf == null || _activePdf!.publicUrl != effectiveUrl || _activePdf!.id != effectiveId;
    final isDifferentSync = _pdfSyncState.currentPage != page ||
        _pdfSyncState.totalPages != total ||
        _pdfSyncState.zoomScale != zoom ||
        _canvasMode != TalaqqiCanvasMode.pdf ||
        !_isMushafOpen;

    if (isDifferentPdf || isDifferentSync) {
      setState(() {
        _isMushafOpen = true;
        _canvasMode = TalaqqiCanvasMode.pdf;
        if (isDifferentPdf && effectiveUrl.isNotEmpty) {
          _activePdf = SessionPdfItem(
            id: effectiveId,
            fileName: effectiveName,
            storagePath: '',
            publicUrl: effectiveUrl,
            fileSizeBytes: 0,
          );
        }
        _pdfSyncState = _pdfSyncState.copyWith(
          activePdfId: effectiveId,
          activePdfUrl: effectiveUrl,
          activePdfName: effectiveName,
          currentPage: page,
          totalPages: total,
          zoomScale: zoom,
          scrollRatioX: sx,
          scrollRatioY: sy,
          timestamp: DateTime.now().millisecondsSinceEpoch,
        );
      });
    }
  }

  void _onPdfSwitched(SessionPdfItem pdf) {
    _onUserInteracted();
    setState(() {
      _activePdf = pdf;
      _canvasMode = TalaqqiCanvasMode.pdf;
      _isMushafOpen = true;
      _pdfSyncState = PdfSyncState(
        activePdfId: pdf.id,
        activePdfUrl: pdf.publicUrl,
        activePdfName: pdf.fileName,
        currentPage: 1,
        totalPages: 1,
      );
      _drawingStrokes.clear();
      _currentDrawingStroke = null;
    });

    if (widget.isGuru) {
      _broadcastPdfSync();
    }
  }

  void _onPdfSyncStateChanged(PdfSyncState state) {
    setState(() => _pdfSyncState = state);
    if (widget.isGuru) {
      _broadcastPdfSync();
    }
  }

  void _broadcastPdfSync() {
    final payload = {
      '_event': 'pdf_sync',
      ..._pdfSyncState.toJson(),
    };
    _broadcastLivekitData(payload);
    SupabaseService.syncPdfState(
      orgId: _effectiveOrgId,
      pdfState: _pdfSyncState.toJson(),
    );
    SupabaseService.setTalaqqiSessionState(
      orgId: _effectiveOrgId,
      teacherName: widget.guruName,
      roomName: _effectiveRoomName,
      isLive: true,
      classType: widget.classType,
      halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
      isMushafOpen: false,
      isWhiteboard: false,
      canvasMode: 'pdf',
      activePdfUrl: _pdfSyncState.activePdfUrl,
      activePdfName: _pdfSyncState.activePdfName,
      activePdfId: _pdfSyncState.activePdfId,
    );
  }

  void _togglePdfMode() {
    _onUserInteracted();
    if (_sessionPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada file PDF yang diunggah untuk sesi kelas ini.')),
      );
      return;
    }

    if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf) {
      _closeMushafOrWhiteboard();
    } else {
      if (_activePdf == null && _sessionPdfs.isNotEmpty) {
        _activePdf = _sessionPdfs.first;
      }
      setState(() {
        _isDrawingActive = false;
      });
      _setCanvasMode(TalaqqiCanvasMode.pdf);
    }
  }

  Widget _buildPdfViewerStage(BuildContext context) {
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final bottomOffset = isLandscape ? 68.0 : (widget.isGuru ? 80.0 : 72.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: InteractivePdfViewer(
        bottomOffset: bottomOffset,
        pdfList: _sessionPdfs,
        activePdf: _activePdf,
        isTeacher: widget.isGuru,
        syncState: _pdfSyncState,
        strokes: _drawingStrokes,
        currentStroke: _currentDrawingStroke,
        laserData: _activeLaserData,
        currentTool: _activeAnnotationTool,
        selectedColor: _activeAnnotationColor,
        strokeWidth: 3.5,
        isDrawingActive: _isDrawingActive,
        canvasUpdateNotifier: _canvasUpdateNotifier,
        onPdfSwitched: _onPdfSwitched,
        onSyncStateChanged: _onPdfSyncStateChanged,
        onStrokeStart: _onStrokeStart,
        onStrokeUpdate: _onStrokeUpdate,
        onStrokeEnd: _onStrokeEnd,
        onStrokeErased: _onStrokeErased,
        onLaserPointerMoved: _onLaserMoved,
        onLaserPointerEnded: _onLaserEnded,
        onClosePdf: _closeMushafOrWhiteboard,
      ),
    );
  }

  // --- Handlers Laser Pointer Real-Time (Presisi Tinggi & Auto-Fadeout) ---
  void _onLaserMoved(LaserPointerData laser) {
    _onUserInteracted();
    _laserFadeTimer?.cancel();
    _activeLaserData = laser;
    _canvasUpdateNotifier.value++;
    if (widget.isGuru) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastLaserBroadcastTime > 30) {
        _lastLaserBroadcastTime = now;
        _broadcastLivekitData({
          '_event': 'laser_pointer',
          ...laser.toJson(),
        });
      }
    }
  }

  void _onLaserEnded() {
    if (_activeLaserData != null) {
      if (widget.isGuru) {
        _broadcastLivekitData({
          '_event': 'laser_pointer',
          'act': false,
          'x': _activeLaserData!.nx,
          'y': _activeLaserData!.ny,
          if (_activeLaserData!.ayahNumber != null) 'a': _activeLaserData!.ayahNumber,
          if (_activeLaserData!.surahNumber != null) 's': _activeLaserData!.surahNumber,
          'c': _activeLaserData!.colorValue,
          't': DateTime.now().millisecondsSinceEpoch,
        });
      }
      _laserFadeTimer?.cancel();
      _laserFadeTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) {
          setState(() {
            _activeLaserData = null;
          });
        }
      });
    }
  }

  // --- Handlers Anotasi Guru (Pena, Stabilo, Penghapus, Undo, Clear) ---
  int _lastStrokeBroadcastTime = 0;

  void _onStrokeStart(DrawingStroke stroke) {
    _onUserInteracted();
    setState(() {
      _currentDrawingStroke = stroke;
    });
    if (widget.isGuru) {
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'start_stroke',
        'stroke': stroke.toJson(),
      });
    }
  }

  void _onStrokeUpdate(DrawingStroke stroke) {
    _currentDrawingStroke = stroke;
    _canvasUpdateNotifier.value++;
    if (widget.isGuru) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastStrokeBroadcastTime > 40) {
        _lastStrokeBroadcastTime = now;
        _broadcastLivekitData({
          '_event': 'talaqqi_annotation',
          'annotation_action': 'update_stroke',
          'stroke': stroke.toJson(),
        });
      }
    }
  }

  void _onStrokeEnd(DrawingStroke stroke) {
    setState(() {
      _drawingStrokes.add(stroke);
      _currentDrawingStroke = null;
    });
    if (widget.isGuru) {
      SupabaseService.syncTalaqqiAnnotation(
        orgId: _effectiveOrgId,
        action: 'add_stroke',
        strokeData: stroke.toJson(),
      );
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'add_stroke',
        'stroke': stroke.toJson(),
      });
    }
  }

  void _onStrokeErased(String strokeId) {
    _onUserInteracted();
    setState(() {
      _drawingStrokes.removeWhere((s) => s.id == strokeId);
    });
    if (widget.isGuru) {
      SupabaseService.syncTalaqqiAnnotation(
        orgId: _effectiveOrgId,
        action: 'erase_stroke',
        erasedStrokeId: strokeId,
      );
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'erase_stroke',
        'erased_id': strokeId,
      });
    }
  }

  void _undoLastStroke() {
    _onUserInteracted();
    DrawingStroke? removed;
    setState(() {
      if (_canvasMode == TalaqqiCanvasMode.whiteboard) {
        final index = _drawingStrokes.lastIndexWhere((s) => s.ayahNumber == null);
        if (index != -1) {
          removed = _drawingStrokes.removeAt(index);
        }
      } else {
        final index = _drawingStrokes.lastIndexWhere((s) => s.surahNumber == _currentSurahNumber);
        if (index != -1) {
          removed = _drawingStrokes.removeAt(index);
        }
      }
    });

    if (removed != null && widget.isGuru) {
      SupabaseService.syncTalaqqiAnnotation(
        orgId: _effectiveOrgId,
        action: 'erase_stroke',
        erasedStrokeId: removed!.id,
      );
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'erase_stroke',
        'erased_id': removed!.id,
      });
    }
  }

  void _clearAllStrokes() {
    _onUserInteracted();
    setState(() {
      if (_canvasMode == TalaqqiCanvasMode.whiteboard) {
        _drawingStrokes.removeWhere((s) => s.ayahNumber == null);
      } else {
        _drawingStrokes.removeWhere((s) => s.surahNumber == _currentSurahNumber);
      }
      _currentDrawingStroke = null;
    });
    if (widget.isGuru) {
      SupabaseService.syncTalaqqiAnnotation(
        orgId: _effectiveOrgId,
        action: 'full_sync',
        allStrokes: _drawingStrokes.map((s) => s.toJson()).toList(),
      );
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'full_sync',
        'all_strokes': _drawingStrokes.map((s) => s.toJson()).toList(),
      });
    }
  }

  void _onUserInteracted() {
    // Keep controls permanently visible
  }


  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        _sessionSecondsNotifier.value++;
      }
    });
  }

  void _broadcastLivekitData(Map<String, dynamic> payload) {
    if (_livekitRoom != null && _livekitRoom!.localParticipant != null) {
      try {
        final bytes = utf8.encode(jsonEncode(payload));
        _livekitRoom!.localParticipant!.publishData(bytes, reliable: true);
      } catch (e) {
        debugPrint('[Wasl LiveKit Data] Send Error: $e');
      }
    }
  }

  void _handleIncomingLivekitData(Map<String, dynamic> data) async {
    if (!mounted) return;
    final eventType = data['_event'] as String?;

    if (eventType != null) {
      switch (eventType) {
        case 'session_update':
          if (!widget.isGuru) {
            final hasGuruInLivekit = _livekitRoom?.remoteParticipants.values.any(
                    (p) => p.identity.startsWith('guru') || (!widget.isGuru && _livekitRoom!.remoteParticipants.isNotEmpty)) ??
                false;
            setState(() {
              if (data['teacher_name'] != null && (data['teacher_name'] as String).isNotEmpty) {
                _remoteGuruName = data['teacher_name'];
              }
              _isRemoteGuruLive = hasGuruInLivekit || (data['is_live'] == true);
              if (data.containsKey('teacher_mic_on')) {
                _isRemoteGuruMicOn = data['teacher_mic_on'] == true;
              }
              if (data['is_temporary_away'] == true) {
                _isTeacherTemporaryAway = true;
                _isTeacherReconnecting = false;
              } else if (data['is_live'] == true) {
                _isTeacherTemporaryAway = false;
              }
            });
            if (data['is_live'] == false && !hasGuruInLivekit && !_isEndingSessionForAll) {
              _handleSessionEndedByTeacher();
            }
          }
          break;

        case 'teacher_away':
          if (!widget.isGuru) {
            setState(() {
              _isTeacherTemporaryAway = true;
              _isTeacherReconnecting = false;
            });
          }
          break;

        case 'teacher_rejoined':
          if (!widget.isGuru) {
            setState(() {
              _isTeacherTemporaryAway = false;
              _isTeacherReconnecting = false;
              _isRemoteGuruLive = true;
            });
            unawaited(_republishLocalStudentMedia());
            _broadcastLivekitData({
              '_event': 'student_interaction',
              'action': 'join',
              'student_id': widget.santriName,
              'santri_name': widget.santriName,
              'hand_raised': _isHandRaised,
              'student_mic_on': _isMicOn,
              'student_camera_on': _isCameraOn,
            });
          }
          break;

        case 'session_ended':
          if (!widget.isGuru) {
            _handleSessionEndedByTeacher(force: true);
          }
          break;

        case 'mushaf_sync':
          _applyMushafSync(data);
          break;

        case 'pdf_sync':
          _applyPdfSync(data);
          break;

        case 'pdf_close':
          // Guru menutup PDF — langsung tutup di sisi Murid via LiveKit real-time
          if (!widget.isGuru && _isMushafOpen) {
            setState(() {
              _isMushafOpen = false;
              _canvasMode = TalaqqiCanvasMode.mushaf;
            });
          }
          break;

        case 'student_interaction':
          final sId = (data['student_id'] ?? data['santri_name'] ?? 'santri').toString();
          final sName = (data['santri_name'] ?? 'Santri').toString();
          final isJoin = data['action'] == 'join';
          final isLeave = data['action'] == 'leave';
          final sJoinedAt = data['joined_at'] != null
              ? (DateTime.tryParse(data['joined_at'].toString()) ?? DateTime.now())
              : DateTime.now();

          if (widget.isGuru) {
            if (isLeave) {
              _privateOccupancyUnlockTimer?.cancel();
              setState(() {
                _removeHalaqohParticipant(sId.isNotEmpty ? sId : sName);
                _clearPrivateSantriLocally();
              });
              _setPrivateOccupied(false);
              break;
            }

            if (!isJoin && data['action'] == 'heartbeat' && !_isPrivateSantriPresent()) {
              break;
            }

            final participantKey = _normalizeParticipantKey(sId.isNotEmpty ? sId : sName);
            setState(() {
              _upsertHalaqohParticipant(
                rawId: sId,
                name: sName,
                joinedAt: sJoinedAt,
                isHandRaised: data.containsKey('hand_raised') ? data['hand_raised'] == true : null,
                isMicOn: data.containsKey('student_mic_on') ? data['student_mic_on'] == true : null,
                isCameraOn: data.containsKey('student_camera_on') ? data['student_camera_on'] == true : null,
                isSpotlighted: _spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == participantKey,
                isOnline: true,
              );

              // Update primary remote santri name & flags if in private mode or if spotlighted
              if (widget.classType == 'private' || (_spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == participantKey) || _spotlightedStudentId == null) {
                _remoteSantriName = _spotlightedStudentName ?? sName;
                _isRemoteSantriOnline = true;
                if (data.containsKey('hand_raised')) {
                  _isRemoteSantriHandRaised = data['hand_raised'] == true;
                }
                if (data.containsKey('student_mic_on')) {
                  _isRemoteSantriMicOn = data['student_mic_on'] == true;
                }
                if (data.containsKey('student_camera_on')) {
                  _isRemoteSantriCameraOn = data['student_camera_on'] == true;
                }
              }
            });

            if (isJoin && widget.classType == 'private') {
              _markPrivateSantriPresent(rawId: sId, name: sName);
            }

            if (isJoin) {
              _broadcastLivekitData({
                '_event': 'mushaf_sync',
                'current_surah_number': _currentSurahNumber,
                'current_surah_name': _currentSurahName,
                'is_mushaf_open': _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                'font_multiplier': _mushafFontSizeMultiplier,
              });
              if (_spotlightedStudentId != null) {
                _broadcastLivekitData({
                  '_event': 'halaqoh_spotlight',
                  'action': 'start',
                  'target_id': _spotlightedStudentId,
                  'target_name': _spotlightedStudentName,
                });
              }
            }
            if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard) {
              _broadcastLivekitData({
                '_event': 'whiteboard_sync',
                'is_whiteboard': true,
              });
            }
            if (_drawingStrokes.isNotEmpty) {
              _broadcastLivekitData({
                '_event': 'talaqqi_annotation',
                'annotation_action': 'full_sync',
                'all_strokes': _drawingStrokes.map((s) => s.toJson()).toList(),
              });
            }
          }
          break;

        case 'halaqoh_spotlight':
          final rawTargetId = data['target_id'] as String?;
          final rawTargetName = data['target_name'] as String?;
          final action = data['action'] as String?;

          final targetId = (rawTargetId != null && rawTargetId.trim().isNotEmpty) ? rawTargetId.trim() : null;
          final targetName = (rawTargetName != null && rawTargetName.trim().isNotEmpty) ? rawTargetName.trim() : null;

          final targetCleanKey = _normalizeParticipantKey(targetId ?? targetName ?? '');
          final targetNameCleanKey = _normalizeParticipantKey(targetName ?? '');
          final myKey = _normalizeParticipantKey(widget.santriName);

          final isTargetMe = (targetCleanKey.isNotEmpty && targetCleanKey == myKey) ||
              (targetNameCleanKey.isNotEmpty && targetNameCleanKey == myKey);

          if (action == 'start') {
            setState(() {
              _spotlightedStudentId = targetId;
              _spotlightedStudentName = targetName;
              _remoteSantriName = targetName ?? 'Santri';
              _isRemoteSantriOnline = true;
              if (!widget.isGuru) {
                _isSpotlightedByTeacher = isTargetMe;
              }
              for (final p in _halaqohRoster.values) {
                final pKey = _normalizeParticipantKey(p.id);
                final pNameKey = _normalizeParticipantKey(p.name);
                p.isSpotlighted = (pKey == targetCleanKey || pNameKey == targetNameCleanKey || pKey == targetNameCleanKey);
              }
            });

            if (!widget.isGuru && isTargetMe) {
              if (mounted) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(Icons.stars_rounded, color: Colors.amber, size: 24),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '🌟 Giliran Tilawah Anda Dimulai! Silakan aktifkan mikrofon / kamera.',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    duration: const Duration(seconds: 5),
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: const Color(0xFF0F766E),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                );
              }
            }
          } else {
            // ACTION == 'end' (Sesi panggilan selesai - tutup kamera/mic santri dan kembali ke kamera Ustadz)
            final wasSpotlightedMe = _isSpotlightedByTeacher || isTargetMe;
            setState(() {
              _spotlightedStudentId = null;
              _spotlightedStudentName = null;
              _isRemoteSantriCameraOn = false;
              _isRemoteSantriMicOn = false;
              if (widget.isGuru) {
                _remoteVideoTrack = null;
              }
              if (!widget.isGuru) {
                _isSpotlightedByTeacher = false;
                if (wasSpotlightedMe) {
                  _isCameraOn = false;
                  _isMicOn = false;
                  _localVideoTrack = null;
                }
              }
              for (final p in _halaqohRoster.values) {
                p.isSpotlighted = false;
              }
            });

            if (!widget.isGuru && wasSpotlightedMe) {
              // Langsung matikan kamera & mic di stream LiveKit lokal
              if (_livekitRoom != null && _livekitRoom!.localParticipant != null) {
                unawaited(_livekitRoom!.localParticipant!.setCameraEnabled(false));
                unawaited(_livekitRoom!.localParticipant!.setMicrophoneEnabled(false));
              }

              // Broadcast status kamera & mic santri ke seluruh room
              _broadcastLivekitData({
                '_event': 'camera_toggle',
                'camera_on': false,
                'is_guru': false,
                'santri_name': widget.santriName,
              });
              _broadcastLivekitData({
                '_event': 'student_interaction',
                'action': 'mic_camera_update',
                'student_id': widget.santriName,
                'santri_name': widget.santriName,
                'student_mic_on': false,
                'student_camera_on': false,
              });

              if (mounted) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, color: AppColors.brandMint, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '✅ Giliran tilawah selesai. Kamera & mic ditutup, kembali ke mode menyimak.',
                            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                    duration: const Duration(seconds: 3),
                    backgroundColor: AppColors.brandDarkNavy,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                );
              }
            }
          }
          break;

        case 'halaqoh_mute_all':
          if (!widget.isGuru) {
            if (_isMicOn) {
              setState(() => _isMicOn = false);
              if (_livekitRoom != null) {
                _livekitRoom!.localParticipant?.setMicrophoneEnabled(false);
              }
            }
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '🔇 Ustadz mengheningkan seluruh mikrofon kelas.',
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                  ),
                  duration: const Duration(seconds: 3),
                  backgroundColor: AppColors.brandDarkNavy,
                ),
              );
            }
          }
          break;

        case 'talaqqi_annotation':
          _applyAnnotationSync(data);
          break;

        case 'laser_pointer':
          if (!widget.isGuru) {
            final laser = LaserPointerData.fromJson(data);
            _laserFadeTimer?.cancel();
            setState(() {
              if (laser.isActive) {
                _activeLaserData = laser;
              } else {
                _laserFadeTimer = Timer(const Duration(milliseconds: 600), () {
                  if (mounted) {
                    setState(() {
                      _activeLaserData = null;
                    });
                  }
                });
              }
            });
          }
          break;

        case 'whiteboard_sync':
          if (!widget.isGuru) {
            final isWb = data['is_whiteboard'] == true;
            setState(() {
              if (isWb) {
                _canvasMode = TalaqqiCanvasMode.whiteboard;
                _isMushafOpen = true;
              } else if (_canvasMode == TalaqqiCanvasMode.whiteboard) {
                _canvasMode = TalaqqiCanvasMode.mushaf;
                _isMushafOpen = false;
              }
            });
          }
          break;


        case 'camera_toggle':
          final camOn = data['camera_on'] == true;
          final isGuru = data['is_guru'] == true;
          final sName = (data['santri_name'] ?? data['student_id'] ?? '').toString().trim();
          final sId = (data['student_id'] ?? '').toString().trim();
          // Hanya update flag boolean saja. JANGAN nullifikasi _remoteVideoTrack di sini
          // karena LiveKit TrackSubscribed/TrackMuted/TrackUnmuted event sudah mengatur
          // _remoteVideoTrack secara akurat. Mengeset null di sini menyebabkan race
          // condition dengan event listener yang menghasilkan rapid null→set→null→set
          // siklus yang memicu flicker kamera di web build.
          {
            bool needsRebuild = false;
            if (isGuru) {
              if (_isRemoteGuruCameraOn != camOn) {
                _isRemoteGuruCameraOn = camOn;
                needsRebuild = true;
              }
            } else {
              if (_isRemoteSantriCameraOn != camOn) {
                _isRemoteSantriCameraOn = camOn;
                needsRebuild = true;
              }
              final sKey = _normalizeParticipantKey(sId.isNotEmpty ? sId : sName);
              final sNameKey = _normalizeParticipantKey(sName);
              for (final p in _halaqohRoster.values) {
                final itemKey = _normalizeParticipantKey(p.id);
                final itemNameKey = _normalizeParticipantKey(p.name);
                if (itemKey == sKey || itemNameKey == sNameKey || itemKey == sNameKey || itemNameKey == sKey) {
                  if (p.isCameraOn != camOn) {
                    p.isCameraOn = camOn;
                    needsRebuild = true;
                  }
                }
              }
            }
            if (needsRebuild) {
              setState(() {});
            }
          }
          break;

        case 'mushaf_scroll':
          _applyMushafScrollSync(data);
          break;
      }
      return;
    }

    // Fallback for untagged events
    if (data.containsKey('is_live')) {
      if (!widget.isGuru) {
        final hasGuruInLivekit = _livekitRoom?.remoteParticipants.values.any(
                (p) => p.identity.startsWith('guru') || (!widget.isGuru && _livekitRoom!.remoteParticipants.isNotEmpty)) ??
            false;
        setState(() {
          if (data['teacher_name'] != null && (data['teacher_name'] as String).isNotEmpty) {
            _remoteGuruName = data['teacher_name'];
          }
          _isRemoteGuruLive = hasGuruInLivekit || (data['is_live'] == true);
          if (data.containsKey('teacher_mic_on')) {
            _isRemoteGuruMicOn = data['teacher_mic_on'] == true;
          }
        });
      }
    } else if (data.containsKey('is_whiteboard')) {
      if (!widget.isGuru) {
        final isWb = data['is_whiteboard'] == true;
        setState(() {
          if (isWb) {
            _canvasMode = TalaqqiCanvasMode.whiteboard;
            _isMushafOpen = true;
          } else {
            _canvasMode = TalaqqiCanvasMode.mushaf;
            _isMushafOpen = false;
          }
        });
      }
    } else if (data.containsKey('current_surah_number') || data.containsKey('is_mushaf_open')) {
      _applyMushafSync(data);
    }
  }

  // ============================================================================
  // LIVEKIT SFU ROOM & MEDIA STREAM INITIALIZATION
  // ============================================================================
  Future<void> _initLiveKitSFU() async {
    var claimedPrivateSeat = false;
    var occupancyOrgId = '';

    Future<void> releaseClaimedPrivateSeatIfSelf() async {
      if (!claimedPrivateSeat || occupancyOrgId.isEmpty) return;
      claimedPrivateSeat = false;
      try {
        final current = await SupabaseService.fetchActiveSession(occupancyOrgId);
        final occName = (current?['active_student_name'] ?? '').toString().trim();
        final occClean = occName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        final myClean = widget.santriName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (occClean.isEmpty || occClean == myClean) {
          await SupabaseService.updateSessionOccupied(
            orgId: occupancyOrgId,
            isOccupied: false,
            studentName: '',
          ).timeout(const Duration(seconds: 4), onTimeout: () {});
        }
      } catch (_) {}
    }

    try {
      final session = await SupabaseService.getLocalUserSession();
      String effectiveOrgId = (widget.orgId != null && widget.orgId!.trim().isNotEmpty)
          ? widget.orgId!.trim()
          : (session['orgId'] ?? '');

      if (effectiveOrgId.isEmpty || effectiveOrgId == 'default_org') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error: ID Lembaga tidak valid.')),
          );
          Navigator.of(context).pop();
        }
        return;
      }

      final servers = await ServerRoutingService.getAvailableServers(effectiveOrgId);
      if (widget.isGuru) {
        await _ensurePrivateSessionRoom(effectiveOrgId);
      } else {
        if (_effectiveRoomName.isEmpty || _effectiveRoomName.endsWith('_closed') || _effectiveRoomName == 'private_$effectiveOrgId' || _effectiveRoomName.contains('_room')) {
          final active = await SupabaseService.fetchActiveSession(effectiveOrgId);
          if (active != null && active['room_name'] != null && !active['room_name'].toString().endsWith('_closed')) {
            _effectiveRoomName = active['room_name'].toString();
          } else if (widget.roomName != null && widget.roomName!.isNotEmpty && !widget.roomName!.endsWith('_closed')) {
            _effectiveRoomName = widget.roomName!;
          } else {
            _effectiveRoomName = 'private_$effectiveOrgId';
          }
        }
      }
      final roomName = _effectiveRoomName;
      final identity = widget.isGuru
          ? 'guru_${widget.guruName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}'
          : 'santri_${widget.santriName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

      // Cek + klaim occupancy sebelum konek LiveKit agar santri kedua tertahan di home.
      if (widget.classType == 'private' && !widget.isGuru) {
        occupancyOrgId = effectiveOrgId;
        final occupancy = await SupabaseService.fetchActiveSession(effectiveOrgId);
        if (occupancy != null) {
          final occCount = (occupancy['active_student_count'] as num?)?.toInt() ?? 0;
          final occName = (occupancy['active_student_name'] ?? '').toString().trim();
          final occClean = occName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final myClean = widget.santriName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final isSelf = occClean.isNotEmpty && occClean == myClean;
          if (occCount > 0 && occName.isNotEmpty && !isSelf) {
            if (mounted) {
              _showPrivateRoomOccupiedDialog(occName);
            }
            return;
          }
        }
        await SupabaseService.updateSessionOccupied(
          orgId: effectiveOrgId,
          isOccupied: true,
          studentName: widget.santriName,
        );
        claimedPrivateSeat = true;
      }

      Room? connectedRoom;
      for (final srv in servers) {
        if (srv.status == 'offline') continue;
        try {
          debugPrint('[Wasl LiveKit] Mencoba koneksi ke server: ${srv.name} (${srv.livekitUrl})');
          final token = LivekitService.generateAccessToken(
            roomName: roomName,
            participantIdentity: identity,
            participantName: widget.isGuru ? widget.guruName : widget.santriName,
            apiKey: srv.livekitApiKey,
            apiSecret: srv.livekitApiSecret,
          );
          final room = await LivekitService.connectToRoom(
            livekitUrl: srv.livekitUrl,
            token: token,
          ).timeout(const Duration(seconds: 8));
          connectedRoom = room;
          debugPrint('[Wasl LiveKit] Sukses terkoneksi ke: ${srv.name}');
          break;
        } catch (e) {
          debugPrint('[Wasl LiveKit] Gagal konek ke ${srv.name}: $e. Mencoba server berikutnya...');
        }
      }

      if (connectedRoom == null) {
        debugPrint('[Wasl LiveKit] Mencoba default fallback LiveKit Cloud Singapore...');
        final token = LivekitService.generateAccessToken(
          roomName: roomName,
          participantIdentity: identity,
          participantName: widget.isGuru ? widget.guruName : widget.santriName,
        );
        connectedRoom = await LivekitService.connectToRoom(
          livekitUrl: LivekitService.defaultLivekitUrl,
          token: token,
        );
      }

      final room = connectedRoom;

      if (!mounted) {
        await releaseClaimedPrivateSeatIfSelf();
        await room.disconnect();
        await room.dispose();
        return;
      }

      // Private 1-on-1 Gating Check: Hanya 1 santri yang diperbolehkan di dalam kelas private
      if (widget.classType == 'private' && !widget.isGuru) {
        final existingSantri = room.remoteParticipants.values.where((p) {
          final isSantri = p.identity.startsWith('santri') && p.identity != identity;
          if (!isSantri) return false;
          final pClean = p.name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final myClean = widget.santriName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final isSame = pClean.isNotEmpty && pClean == myClean;
          return !isSame;
        }).toList();

        if (existingSantri.isNotEmpty) {
          final occName = existingSantri.first.name.isNotEmpty ? existingSantri.first.name : 'santri lain';
          debugPrint('[Wasl Private Gating] Room is occupied by: $occName. Rejecting second student.');
          claimedPrivateSeat = false;
          unawaited(
            SupabaseService.updateSessionOccupied(
              orgId: effectiveOrgId,
              isOccupied: true,
              studentName: occName,
            ).timeout(const Duration(seconds: 4), onTimeout: () {}),
          );
          await room.disconnect();
          await room.dispose();
          if (mounted) {
            _showPrivateRoomOccupiedDialog(occName);
          }
          return;
        }

        // Daftarkan presence Santri di WebSocket agar murid lain langsung tahu ruang terisi (<20ms)
        SupabaseService.trackStudentPresence(
          orgId: effectiveOrgId,
          studentName: widget.santriName,
        );
      }

      _livekitRoom = room;
      if (mounted) {
        setState(() {
          _isLivekitConnected = true;
        });
      }
      _livekitListener = room.createListener();

      _livekitListener!
        ..on<RoomReconnectingEvent>((_) {
          if (mounted) setState(() => _isLocalReconnecting = true);
        })
        ..on<RoomReconnectedEvent>((_) {
          if (mounted) {
            setState(() => _isLocalReconnecting = false);
            if (widget.isGuru) {
              _broadcastLivekitData({
                '_event': 'mushaf_sync',
                'current_surah_number': _currentSurahNumber,
                'current_surah_name': _currentSurahName,
                'is_mushaf_open': _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                'font_multiplier': _mushafFontSizeMultiplier,
              });
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard) {
                _broadcastLivekitData({
                  '_event': 'whiteboard_sync',
                  'is_whiteboard': true,
                });
              }
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf && _activePdf != null) {
                _broadcastLivekitData({
                  '_event': 'pdf_sync',
                  ..._pdfSyncState.toJson(),
                });
              }
              if (_drawingStrokes.isNotEmpty) {
                _broadcastLivekitData({
                  '_event': 'talaqqi_annotation',
                  'annotation_action': 'full_sync',
                  'all_strokes': _drawingStrokes.map((s) => s.toJson()).toList(),
                });
              }
            } else {
              _broadcastLivekitData({
                '_event': 'student_interaction',
                'action': 'join',
                'santri_name': widget.santriName,
                'hand_raised': _isHandRaised,
                'student_mic_on': _isMicOn,
                'student_camera_on': _isCameraOn,
              });
            }
          }
        })
        ..on<RoomDisconnectedEvent>((_) {
          if (mounted) setState(() => _isLocalReconnecting = false);
        })
        ..on<ParticipantConnectionQualityUpdatedEvent>((event) {
          if (mounted) {
            final isLocal = event.participant is LocalParticipant ||
                (room.localParticipant != null &&
                    event.participant.identity == room.localParticipant!.identity);
            final quality = event.connectionQuality;
            setState(() {
              if (isLocal) {
                _localConnectionQuality = quality;
              } else {
                final isSantri = event.participant.identity.startsWith('santri');
                final isGuru = event.participant.identity.startsWith('guru') || (!isSantri);
                if ((widget.isGuru && isSantri) || (!widget.isGuru && isGuru)) {
                  _remoteConnectionQuality = quality;
                }
                final pKey = _normalizeParticipantKey(event.participant.identity);
                final pNameKey = _normalizeParticipantKey(event.participant.name);
                for (final p in _halaqohRoster.values) {
                  final itemKey = _normalizeParticipantKey(p.id);
                  final itemNameKey = _normalizeParticipantKey(p.name);
                  if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
                    p.connectionQuality = quality;
                  }
                }
              }
            });
          }
        })
        ..on<DataReceivedEvent>((event) {
          if (!widget.isGuru) {
            _recordTeacherHeartbeat();
          }
          try {
            final jsonStr = utf8.decode(event.data);
            final data = jsonDecode(jsonStr) as Map<String, dynamic>;
            _handleIncomingLivekitData(data);
          } catch (e) {
            debugPrint('[Wasl LiveKit Data] Parse error: $e');
          }
        })
        ..on<TrackSubscribedEvent>((event) {
          if (mounted) {
            final isSantri = event.participant.identity.startsWith('santri');
            final isGuru = event.participant.identity.startsWith('guru') || (!isSantri);
            setState(() {
              if (event.track is VideoTrack) {
                final vTrack = event.track as VideoTrack;
                if (isGuru) {
                  _remoteVideoTrack = vTrack;
                  _isRemoteGuruLive = true;
                  _isRemoteGuruCameraOn = true;
                } else if (isSantri) {
                  _isRemoteSantriOnline = true;
                  _isRemoteSantriCameraOn = true;
                  if (widget.isGuru) {
                    _remoteVideoTrack = vTrack;
                  }
                }
                // Update di halaqoh roster jika ada
                final pKey = _normalizeParticipantKey(event.participant.identity);
                final pNameKey = _normalizeParticipantKey(event.participant.name);
                for (final p in _halaqohRoster.values) {
                  final itemKey = _normalizeParticipantKey(p.id);
                  final itemNameKey = _normalizeParticipantKey(p.name);
                  if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
                    p.isCameraOn = true;
                  }
                }
              }
            });
          }
        })
        ..on<TrackUnsubscribedEvent>((event) {
          if (mounted) {
            setState(() {
              if (event.track == _remoteVideoTrack) {
                _remoteVideoTrack = null;
              }
            });
          }
        })
        ..on<TrackMutedEvent>((event) {
          final isLocal = event.participant is LocalParticipant ||
              (room.localParticipant != null &&
                  event.participant.identity == room.localParticipant!.identity);
          if (isLocal) {
            if (event.publication.kind == TrackType.VIDEO && mounted) {
              setState(() {
                _localVideoTrack = null;
              });
            }
            return;
          }

          // Catatan penting untuk WebRTC LiveKit SFU:
          // Pada remote participant di platform Web, TrackMutedEvent sering dipicu secara
          // transient oleh fluktuasi bandwidth / jitter jaringan seluler.
          // JANGAN men-null-kan _remoteVideoTrack atau mematikan _isRemoteSantriCameraOn di sini
          // karena akan menghancurkan VideoTrackRenderer di DOM Web dan memicu siklus flicker
          // serta mengubah status bolak-balik ke 'Santri Terhubung'.
          // Penutupan kamera remote secara riil ditangani oleh TrackUnpublishedEvent dan pesan data 'camera_toggle'.
        })
        ..on<TrackUnmutedEvent>((event) {
          final isLocal = event.participant is LocalParticipant ||
              (room.localParticipant != null &&
                  event.participant.identity == room.localParticipant!.identity);
          if (isLocal) {
            if (event.publication.kind == TrackType.VIDEO && mounted) {
              setState(() {
                if (event.publication.track is VideoTrack) {
                  _localVideoTrack = event.publication.track as VideoTrack;
                }
              });
            }
            return;
          }

          if (event.publication.kind == TrackType.VIDEO && mounted) {
            final isSantri = event.participant.identity.startsWith('santri');
            final isGuru = event.participant.identity.startsWith('guru') || (!isSantri);
            setState(() {
              if (isGuru) {
                _isRemoteGuruCameraOn = true;
                if (event.publication.track is VideoTrack) {
                  _remoteVideoTrack = event.publication.track as VideoTrack;
                }
              } else if (isSantri) {
                _isRemoteSantriCameraOn = true;
                if (widget.isGuru && event.publication.track is VideoTrack) {
                  _remoteVideoTrack = event.publication.track as VideoTrack;
                }
              }
              final pKey = _normalizeParticipantKey(event.participant.identity);
              final pNameKey = _normalizeParticipantKey(event.participant.name);
              for (final p in _halaqohRoster.values) {
                final itemKey = _normalizeParticipantKey(p.id);
                final itemNameKey = _normalizeParticipantKey(p.name);
                if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
                  p.isCameraOn = true;
                }
              }
            });
          }
        })
        ..on<TrackPublishedEvent>((event) {
          if (mounted) {
            final isLocal = event.participant is LocalParticipant ||
                (room.localParticipant != null &&
                  event.participant.identity == room.localParticipant!.identity);
            if (isLocal && event.publication.track is VideoTrack) {
              _localVideoTrack = event.publication.track as VideoTrack;
            } else if (!isLocal && !event.publication.subscribed) {
              unawaited(event.publication.subscribe());
            }
            setState(() {});
          }
        })
        ..on<TrackUnpublishedEvent>((event) {
          final isLocal = event.participant is LocalParticipant ||
              (room.localParticipant != null &&
                  event.participant.identity == room.localParticipant!.identity);
          if (isLocal) {
            if (event.publication.kind == TrackType.VIDEO && mounted) {
              setState(() {
                _localVideoTrack = null;
              });
            }
            return;
          }

          if (event.publication.kind == TrackType.VIDEO && mounted) {
            setState(() {
              final isSantri = event.participant.identity.startsWith('santri');
              final isGuru = event.participant.identity.startsWith('guru') || (!isSantri);
              if (isGuru) {
                _isRemoteGuruCameraOn = false;
                _remoteVideoTrack = null;
              } else if (isSantri) {
                _isRemoteSantriCameraOn = false;
                if (widget.isGuru) {
                  _remoteVideoTrack = null;
                }
              }
              final pKey = _normalizeParticipantKey(event.participant.identity);
              final pNameKey = _normalizeParticipantKey(event.participant.name);
              for (final p in _halaqohRoster.values) {
                final itemKey = _normalizeParticipantKey(p.id);
                final itemNameKey = _normalizeParticipantKey(p.name);
                if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
                  p.isCameraOn = false;
                }
              }
            });
          }
        })
        ..on<ParticipantConnectedEvent>((event) {
          if (mounted) {
            final isSantri = event.participant.identity.startsWith('santri');
            final isGuru = event.participant.identity.startsWith('guru') || (!isSantri);
            setState(() {
              if (widget.isGuru && isSantri) {
                _isRemoteSantriOnline = true;
                final sName = event.participant.name.isNotEmpty
                    ? event.participant.name
                    : 'Santri';
                final sId = event.participant.identity;
                _upsertHalaqohParticipant(
                  rawId: sId,
                  name: sName,
                  joinedAt: DateTime.now(),
                  isOnline: true,
                );
                _remoteSantriName = sName;
              } else if (!widget.isGuru && isGuru) {
                _recordTeacherHeartbeat();
                _isRemoteGuruLive = true;
                _isTeacherReconnecting = false;
                _isTeacherTemporaryAway = false;
                _reconnectTimer?.cancel();
                _teacherDisconnectedSeconds = 0;
                _remoteGuruName = event.participant.name.isNotEmpty
                    ? event.participant.name
                    : _remoteGuruName;
              }
            });

            if (widget.isGuru && isSantri) {
              _markPrivateSantriPresent(
                rawId: event.participant.identity,
                name: event.participant.name.isNotEmpty ? event.participant.name : 'Santri',
              );
              _broadcastLivekitData({
                '_event': 'mushaf_sync',
                'current_surah_number': _currentSurahNumber,
                'current_surah_name': _currentSurahName,
                'is_mushaf_open': _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                'font_multiplier': _mushafFontSizeMultiplier,
              });
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard) {
                _broadcastLivekitData({
                  '_event': 'whiteboard_sync',
                  'is_whiteboard': true,
                });
              }
              if (_isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf && _activePdf != null) {
                _broadcastLivekitData({
                  '_event': 'pdf_sync',
                  ..._pdfSyncState.toJson(),
                });
              }
              if (_drawingStrokes.isNotEmpty) {
                _broadcastLivekitData({
                  '_event': 'talaqqi_annotation',
                  'annotation_action': 'full_sync',
                  'all_strokes': _drawingStrokes.map((s) => s.toJson()).toList(),
                });
              }
            } else if (!widget.isGuru) {
              unawaited(_republishLocalStudentMedia());
              _broadcastLivekitData({
                '_event': 'student_interaction',
                'action': 'join',
                'student_id': widget.santriName,
                'santri_name': widget.santriName,
                'hand_raised': _isHandRaised,
                'student_mic_on': _isMicOn,
                'student_camera_on': _isCameraOn,
              });
            }
          }
        })
        ..on<ParticipantDisconnectedEvent>((event) {
          if (mounted) {
            setState(() {
              if (widget.isGuru) {
                _removeHalaqohParticipant(event.participant.identity);
                if (_spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == _normalizeParticipantKey(event.participant.identity)) {
                  _spotlightedStudentId = null;
                  _spotlightedStudentName = null;
                }
                final hasSantri = _halaqohRoster.isNotEmpty || _hasLivekitRemoteSantri();
                if (widget.classType == 'private') {
                  if (hasSantri) {
                    _isRemoteSantriOnline = true;
                    _setPrivateOccupied(true);
                  } else {
                    // Jangan clear occupancy dulu: reconnect LiveKit sering memicu disconnect palsu.
                    _schedulePrivateUnlockIfEmpty();
                  }
                } else {
                  _isRemoteSantriOnline = hasSantri;
                  if (!hasSantri) {
                    _clearPrivateSantriLocally();
                  }
                }
              } else {
                final isGuruDisconnected = event.participant.identity.startsWith('guru') ||
                    (!event.participant.identity.startsWith('santri'));
                final stillHasGuru = room.remoteParticipants.values
                    .any((p) => (p.identity.startsWith('guru') || !p.identity.startsWith('santri')) && p.identity != event.participant.identity);
                if (isGuruDisconnected && !stillHasGuru) {
                  _isRemoteGuruLive = false;
                  _isRemoteGuruCameraOn = false;
                  _remoteVideoTrack = null;
                  if (!_isEndingSessionForAll && !_isTeacherTemporaryAway) {
                    _isTeacherReconnecting = true;
                    _teacherDisconnectedSeconds = 0;
                    _reconnectTimer?.cancel();
                    _reconnectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
                      if (mounted) {
                        setState(() => _teacherDisconnectedSeconds++);
                      } else {
                        timer.cancel();
                      }
                    });
                  }
                }
              }
            });
          }
        });

      // Periksa peserta & track yang mungkin sudah ada di room saat kita bergabung
      for (final p in room.remoteParticipants.values) {
        final isSantri = p.identity.startsWith('santri');
        final isGuru = p.identity.startsWith('guru') || (!isSantri);
        if (!widget.isGuru && isGuru) {
          _isRemoteGuruLive = true;
          _remoteConnectionQuality = p.connectionQuality;
          if (p.name.isNotEmpty) _remoteGuruName = p.name;
          for (final pub in p.videoTrackPublications) {
            try {
              if (!pub.subscribed) await pub.subscribe();
            } catch (_) {}
            if (pub.track is VideoTrack) {
              _remoteVideoTrack = pub.track as VideoTrack;
              _isRemoteGuruCameraOn = true;
            }
          }
        }
      }
      await _adoptExistingPrivateSantri(room);

      if (widget.isGuru && widget.classType == 'private' && _isRemoteSantriOnline) {
        _setPrivateOccupied(true, studentName: _privatePresentSantriName());
      }

      if (_isMicOn) {
        try {
          await room.localParticipant?.setMicrophoneEnabled(true);
        } catch (e) {
          debugPrint('[Wasl LiveKit] Auto-publish mic error: $e');
        }
      }

      // Default audio output ke loudspeaker agar suara tilawah terdengar jelas (Mobile only)
      if (!kIsWeb) {
        try {
          await Hardware.instance.setSpeakerphoneOn(true);
        } catch (e) {
          debugPrint('[Wasl LiveKit] Hardware speakerphone init error: $e');
        }
      }

      // Untuk Ustadz (Guru), kamera otomatis diaktifkan saat memulai sesi
      if (widget.isGuru) {
        try {
          await room.localParticipant?.setCameraEnabled(true);
          VideoTrack? vTrack;
          for (final pub in room.localParticipant?.videoTrackPublications ?? []) {
            if (pub.track is VideoTrack) {
              vTrack = pub.track as VideoTrack;
              break;
            }
          }
          if (mounted) {
            setState(() {
              _isCameraOn = true;
              _localVideoTrack = vTrack;
            });
          }
          _broadcastLivekitData({
            '_event': 'camera_toggle',
            'camera_on': true,
            'is_guru': true,
          });
          _broadcastLivekitData({
            '_event': 'teacher_rejoined',
            'request_media': true,
          });
          unawaited(() async {
            await Future<void>.delayed(const Duration(milliseconds: 400));
            if (!mounted || _livekitRoom == null) return;
            await _adoptExistingPrivateSantri(_livekitRoom!);
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            if (!mounted || _livekitRoom == null) return;
            await _adoptExistingPrivateSantri(_livekitRoom!);
          }());
        } catch (e) {
          debugPrint('[Wasl LiveKit] Auto-enable teacher camera error: $e');
        }
      }

      if (mounted) {
        setState(() {
          _isLivekitConnected = true;
        });
      }
      debugPrint('[Wasl LiveKit] Terhubung ke LiveKit Room: $roomName');
    } catch (e) {
      debugPrint('[Wasl LiveKit] Koneksi LiveKit gagal: $e');
      await releaseClaimedPrivateSeatIfSelf();
    }
  }

  Future<void> _toggleCamera() async {
    _onUserInteracted();
    final nextState = !_isCameraOn;
    setState(() => _isCameraLoading = true);

    try {
      if (_livekitRoom != null) {
        await _livekitRoom!.localParticipant?.setCameraEnabled(nextState);
        VideoTrack? vTrack;
        for (final pub in _livekitRoom!.localParticipant?.videoTrackPublications ?? []) {
          if (pub.track is VideoTrack) {
            vTrack = pub.track as VideoTrack;
            break;
          }
        }
        if (mounted) {
          setState(() {
            _isCameraOn = nextState;
            _localVideoTrack = nextState ? vTrack : null;
            _isCameraLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isCameraOn = nextState;
            _isCameraLoading = false;
          });
        }
      }

      // Broadcast toggle status kamera secara instan lewat LiveKit data channel
      _broadcastLivekitData({
        '_event': 'camera_toggle',
        'camera_on': nextState,
        'is_guru': widget.isGuru,
        'student_id': widget.santriName,
        'santri_name': widget.santriName,
      });

      // Sync status kamera ke Supabase
      if (widget.isGuru && !_isEndingSessionForAll) {
        SupabaseService.setTalaqqiSessionState(
          orgId: _effectiveOrgId,
          teacherName: widget.guruName,
          roomName: _effectiveRoomName,
          isLive: true,
          classType: _effectiveClassType,
          halaqohTitle: _effectiveClassType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
          teacherMicOn: _isMicOn,
          teacherCameraOn: _isCameraOn,
          surahNumber: _currentSurahNumber,
          surahName: _currentSurahName,
          isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
          isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
          fontMultiplier: _mushafFontSizeMultiplier,
        );
      } else if (!widget.isGuru) {
        SupabaseService.sendStudentInteraction(
          orgId: _effectiveOrgId,
          santriName: widget.santriName,
          handRaised: _isHandRaised,
          micOn: _isMicOn,
          cameraOn: _isCameraOn,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isCameraOn ? '📹 Kamera LiveKit Aktif' : '📷 Kamera Dinonaktifkan',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            backgroundColor: _isCameraOn ? AppColors.brandTeal : AppColors.brandDarkNavy,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      debugPrint('[Wasl LiveKit Camera] Error: $e');
      if (mounted) {
        setState(() => _isCameraLoading = false);
      }
    }
  }

  Future<void> _toggleMic() async {
    _onUserInteracted();
    final nextState = !_isMicOn;

    try {
      if (_livekitRoom != null) {
        await _livekitRoom!.localParticipant?.setMicrophoneEnabled(nextState);
      }
      setState(() => _isMicOn = nextState);

      if (widget.isGuru && !_isEndingSessionForAll) {
        SupabaseService.setTalaqqiSessionState(
          orgId: _effectiveOrgId,
          teacherName: widget.guruName,
          roomName: _effectiveRoomName,
          isLive: true,
          classType: _effectiveClassType,
          halaqohTitle: _effectiveClassType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
          teacherMicOn: _isMicOn,
          teacherCameraOn: _isCameraOn,
          surahNumber: _currentSurahNumber,
          surahName: _currentSurahName,
          isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
          isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
          fontMultiplier: _mushafFontSizeMultiplier,
        );
      } else {
        SupabaseService.sendStudentInteraction(
          orgId: _effectiveOrgId,
          santriName: widget.santriName,
          handRaised: _isHandRaised,
          micOn: _isMicOn,
          cameraOn: _isCameraOn,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isMicOn
                  ? '🎙️ Mikrofon HD Aktif (Audio Khusus Tilawah)'
                  : '🔇 Mikrofon Dimatikan (Mute)',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            backgroundColor:
                _isMicOn ? AppColors.brandOceanic : AppColors.brandDarkNavy,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      debugPrint('[Wasl LiveKit Mic] Error: $e');
    }
  }

  Future<void> _toggleSpeaker() async {
    _onUserInteracted();
    final nextState = !_isSpeakerOn;
    setState(() => _isSpeakerOn = nextState);

    try {
      await Hardware.instance.setSpeakerphoneOn(nextState);
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nextState ? '🔊 Output: Speakerphone (Loud)' : '🎧 Output: Earpiece / Headset',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            backgroundColor: nextState ? AppColors.brandGold : AppColors.brandOceanic,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      debugPrint('[Wasl LiveKit Speaker] Error toggle speaker: $e');
    }
  }

  Future<void> _toggleHandRaise() async {
    _onUserInteracted();
    setState(() => _isHandRaised = !_isHandRaised);

    await SupabaseService.sendStudentInteraction(
      orgId: _effectiveOrgId,
      santriName: widget.santriName,
      handRaised: _isHandRaised,
      micOn: _isMicOn,
      cameraOn: _isCameraOn,
    );
    _broadcastLivekitData({
      '_event': 'student_interaction',
      'action': 'hand_raise',
      'student_id': widget.santriName,
      'santri_name': widget.santriName,
      'hand_raised': _isHandRaised,
      'student_mic_on': _isMicOn,
      'student_camera_on': _isCameraOn,
    });

    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isHandRaised
                ? '✋ Anda meminta Ustadz untuk mengulang / mengoreksi.'
                : 'Tangan diturunkan.',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          backgroundColor: _isHandRaised
              ? const Color(0xFFD97706)
              : AppColors.brandOceanic,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  // ============================================================================
  // MANAJEMEN HALAQOH: SPOTLIGHT GILIRAN BACA & KONTROL KELAS
  // ============================================================================
  void _spotlightStudent(HalaqohParticipant student) {
    _onUserInteracted();
    setState(() {
      final studentKey = _normalizeParticipantKey(student.id.isNotEmpty ? student.id : student.name);
      final isCurrentlySpotlighted = _spotlightedStudentId != null &&
          _normalizeParticipantKey(_spotlightedStudentId!) == studentKey;

      if (isCurrentlySpotlighted) {
        // Unspotlight - Sesi panggilan santri selesai
        _spotlightedStudentId = null;
        _spotlightedStudentName = null;
        _isRemoteSantriCameraOn = false;
        _isRemoteSantriMicOn = false;
        _remoteVideoTrack = null;
        for (final p in _halaqohRoster.values) {
          p.isSpotlighted = false;
        }
        _broadcastLivekitData({
          '_event': 'halaqoh_spotlight',
          'action': 'end',
          'target_id': student.id,
          'target_name': student.name,
        });
        SupabaseService.updateSessionSpotlight(
          orgId: _effectiveOrgId,
          spotlightedStudentId: null,
          spotlightedStudentName: null,
        );
      } else {
        // Spotlight new student
        for (final p in _halaqohRoster.values) {
          p.isSpotlighted = false;
        }
        final p = _halaqohRoster[studentKey] ?? student;
        p.isSpotlighted = true;
        _spotlightedStudentId = student.id;
        _spotlightedStudentName = student.name;
        _remoteSantriName = student.name;
        _isRemoteSantriCameraOn = p.isCameraOn;
        _isRemoteSantriMicOn = p.isMicOn;
        _broadcastLivekitData({
          '_event': 'halaqoh_spotlight',
          'action': 'start',
          'target_id': student.id,
          'target_name': student.name,
        });
        SupabaseService.updateSessionSpotlight(
          orgId: _effectiveOrgId,
          spotlightedStudentId: student.id,
          spotlightedStudentName: student.name,
        );
      }
    });
  }

  void _muteAllStudents() {
    _onUserInteracted();
    _broadcastLivekitData({
      '_event': 'halaqoh_mute_all',
    });
    setState(() {
      for (final p in _halaqohRoster.values) {
        p.isMicOn = false;
      }
      _isRemoteSantriMicOn = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '🔇 Seluruh mikrofon santri telah dinonaktifkan.',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
          ),
          backgroundColor: AppColors.brandDarkNavy,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  void _showHalaqohRosterSheet() {
    _onUserInteracted();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final uniqueMap = <String, HalaqohParticipant>{};
            for (final p in _halaqohRoster.values) {
              final normKey = _normalizeParticipantKey(p.name.isNotEmpty ? p.name : p.id);
              if (!uniqueMap.containsKey(normKey)) {
                uniqueMap[normKey] = p;
              }
            }
            final participants = uniqueMap.values.toList()
              ..sort((a, b) => a.joinedAt.compareTo(b.joinedAt));

            return Container(
              height: MediaQuery.of(context).size.height * 0.72,
              decoration: const BoxDecoration(
                color: Color(0xFF0F172A),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: Colors.white12, width: 1.2)),
              ),
              child: Column(
                children: [
                  // Drag Handle
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.brandGold.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.groups_rounded,
                            color: AppColors.brandGold,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Daftar Peserta Halaqoh',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                '${participants.length} Santri Hadir • Urutan Kedatangan (FIFO)',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white54),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),

                  // List of Participants
                  Expanded(
                    child: participants.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.hourglass_empty_rounded,
                                    size: 48, color: Colors.white24),
                                const SizedBox(height: 12),
                                Text(
                                  'Belum ada santri yang bergabung.',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            itemCount: participants.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final p = participants[index];
                              final isSpotlight = p.isSpotlighted || (_spotlightedStudentId != null && _normalizeParticipantKey(_spotlightedStudentId!) == _normalizeParticipantKey(p.id));

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isSpotlight
                                      ? AppColors.brandGold.withValues(alpha: 0.12)
                                      : const Color(0xFF1E293B),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSpotlight
                                        ? AppColors.brandGold
                                        : Colors.white.withValues(alpha: 0.08),
                                    width: isSpotlight ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    // Rank Number Badge (#1, #2...)
                                    Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: isSpotlight
                                            ? AppColors.brandGold
                                            : Colors.white12,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Text(
                                          '#${index + 1}',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: isSpotlight ? Colors.black : Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Avatar
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: AppColors.brandMint.withValues(alpha: 0.25),
                                      child: Text(
                                        p.name.isNotEmpty ? p.name[0].toUpperCase() : 'S',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.brandMint,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Name & Status Badges
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  p.name,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: GoogleFonts.plusJakartaSans(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                              if (isSpotlight) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.brandGold,
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    'Membaca',
                                                    style: GoogleFonts.plusJakartaSans(
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: Colors.black,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              // Hand-Raise indicator
                                              if (p.isHandRaised) ...[
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(
                                                        color: const Color(0xFFF59E0B), width: 0.8),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      const Icon(Icons.front_hand_rounded,
                                                          size: 11, color: Color(0xFFF59E0B)),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        'Tanya',
                                                        style: GoogleFonts.plusJakartaSans(
                                                          fontSize: 9.5,
                                                          fontWeight: FontWeight.w700,
                                                          color: const Color(0xFFF59E0B),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                              ],

                                              // Mic indicator
                                              Icon(
                                                p.isMicOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                                                size: 13,
                                                color: p.isMicOn ? AppColors.brandMint : Colors.white38,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                p.isMicOn ? 'Mic On' : 'Mute',
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 10,
                                                  color: Colors.white54,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              _buildNetworkQualityIndicator(
                                                quality: p.connectionQuality,
                                                height: 9.5,
                                                showLabel: true,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Action Button (Panggil Baca / Selesai)
                                    InkWell(
                                      onTap: () {
                                        _spotlightStudent(p);
                                        setSheetState(() {});
                                      },
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 7),
                                        decoration: BoxDecoration(
                                          gradient: isSpotlight
                                              ? const LinearGradient(
                                                  colors: [Color(0xFFE11D48), Color(0xFFBE123C)],
                                                )
                                              : const LinearGradient(
                                                  colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
                                                ),
                                          borderRadius: BorderRadius.circular(10),
                                          boxShadow: [
                                            BoxShadow(
                                              color: (isSpotlight
                                                      ? const Color(0xFFE11D48)
                                                      : const Color(0xFF0D9488))
                                                  .withValues(alpha: 0.35),
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isSpotlight
                                                  ? Icons.stop_circle_rounded
                                                  : Icons.record_voice_over_rounded,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              isSpotlight ? 'Selesai' : 'Panggil',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),

                  // Bottom Action: Mute All
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: Color(0xFF0B1120),
                      border: Border(top: BorderSide(color: Colors.white12)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              _muteAllStudents();
                              setSheetState(() {});
                            },
                            icon: const Icon(Icons.volume_off_rounded, size: 18),
                            label: Text(
                              'Heningkan Semua Santri (Mute All)',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF334155),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _formatDuration(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _showPrivateRoomOccupiedDialog(String studentName) {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.brandGold.withValues(alpha: 0.3)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_clock_rounded, color: Color(0xFFF59E0B), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Sesi Privat Sedang Berlangsung',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Ustadz ${widget.guruName} saat ini sedang menyimak $studentName secara 1-on-1. Mohon menunggu giliran Anda hingga sesi santri sebelumnya selesai.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: Colors.white70,
            height: 1.5,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandOceanic,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(
                'Kembali ke Beranda',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleSessionEndedByTeacher({bool force = false}) {
    if (_isSessionEndedDialogShown || !mounted || widget.isGuru) return;

    if (!force) {
      final joinDuration = DateTime.now().difference(_myJoinTime).inSeconds;
      // Grace period 6 detik saat santri baru join agar tidak terpental saat WebRTC connect
      if (joinDuration < 6) return;
      final hasGuruInLivekit = _livekitRoom?.remoteParticipants.values.any(
              (p) => p.identity.startsWith('guru') || (!widget.isGuru && _livekitRoom!.remoteParticipants.isNotEmpty)) ??
          false;
      if (hasGuruInLivekit) return;
    }

    _isSessionEndedDialogShown = true;

    // 1. Putus koneksi WebRTC / LiveKit seketika & rilis media
    try {
      _livekitRoom?.disconnect();
      _livekitRoom?.dispose();
    } catch (_) {}

    // 2. Hentikan seluruh background timer
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _teacherWatchdogTimer?.cancel();
    _teacherWatchdogTimer = null;
    _timer?.cancel();
    _timer = null;

    // 3. Rilis status kunci ruang private & presence
    SupabaseService.untrackStudentPresence(_effectiveOrgId);
    if (widget.classType == 'private') {
      unawaited(
        SupabaseService.updateSessionOccupied(
          orgId: _effectiveOrgId,
          isOccupied: false,
          studentName: '',
        ),
      );
    }

    // 4. Langsung tutup layar Talaqqi dan kembali ke Beranda Santri
    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppColors.brandGold, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ustadz telah menyelesaikan sesi kelas Talaqqi.',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
                ),
              ),
            ],
          ),
          backgroundColor: Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  void _confirmEndCall() {
    _onUserInteracted();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: widget.isGuru
                    ? AppColors.brandGold.withValues(alpha: 0.15)
                    : AppColors.danger.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                widget.isGuru ? Icons.meeting_room_rounded : Icons.logout_rounded,
                color: widget.isGuru ? AppColors.brandGold : AppColors.danger,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.isGuru ? 'Pilihan Keluar Sesi' : 'Tinggalkan Ruang Talaqqi?',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          widget.isGuru
              ? 'Pilih "Keluar Sementara" jika ingin santri tetap berada di dalam room membaca mushaf, atau "Akhiri Sesi" untuk menyelesaikan kelas bagi seluruh santri.'
              : 'Anda akan keluar dari ruang ini. Sesi ustadz akan tetap berlangsung dan Anda dapat bergabung kembali kapan saja.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: Colors.white70,
            height: 1.5,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: widget.isGuru
            ? [
                // 1. Opsi Keluar Sementara
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _isEndingSessionForAll = false;
                      _broadcastLivekitData({
                        '_event': 'teacher_away',
                        'is_temporary_away': true,
                        'teacher_name': widget.guruName,
                      });
                      unawaited(
                        SupabaseService.setTalaqqiSessionState(
                          orgId: _effectiveOrgId,
                          teacherName: widget.guruName,
                          roomName: _effectiveRoomName,
                          isLive: true,
                          isTemporaryAway: true,
                          classType: widget.classType,
                          halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
                          teacherMicOn: false,
                          teacherCameraOn: false,
                          activeStudentCount: _effectiveClassType == 'halaqoh'
                              ? _halaqohRoster.length
                              : (_isPrivateSantriPresent() ? 1 : 0),
                          activeStudentName: _effectiveClassType == 'halaqoh'
                              ? (_spotlightedStudentName ?? '')
                              : (_isPrivateSantriPresent() ? _privatePresentSantriName() : ''),
                        ).timeout(const Duration(seconds: 2), onTimeout: () {}),
                      );
                      Navigator.pop(dialogCtx);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.pause_circle_outline_rounded, size: 18, color: Colors.white),
                    label: Text(
                      'Keluar Sementara (Santri Tetap di Kelas)',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // 2. Opsi Akhiri Sesi untuk Semua
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      _isEndingSessionForAll = true;
                      _heartbeatTimer?.cancel();
                      _heartbeatTimer = null;

                      // 1. Tandai sesi lokal mati & broadcast session_ended ke seluruh santri secara instan (<20ms)
                      SupabaseService.markSessionLocallyEnded(_effectiveOrgId, classType: widget.classType);
                      SupabaseService.untrackTeacherPresence(_effectiveOrgId);
                      _broadcastLivekitData({
                        '_event': 'session_ended',
                        'is_live': false,
                        'room_name': 'private_${_effectiveOrgId}_closed',
                      });

                      Navigator.pop(dialogCtx);

                      // 2. Kirim update sesi mati ke Supabase DB & Realtime Channel
                      try {
                        await SupabaseService.setTalaqqiSessionState(
                          orgId: _effectiveOrgId,
                          teacherName: widget.guruName,
                          roomName: 'private_${_effectiveOrgId}_closed',
                          isLive: false,
                          classType: widget.classType,
                          halaqohTitle: widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private',
                          teacherMicOn: false,
                          teacherCameraOn: false,
                          activeStudentCount: 0,
                          activeStudentName: '',
                          spotlightedStudentId: '',
                          spotlightedStudentName: '',
                        ).timeout(const Duration(seconds: 2), onTimeout: () {});
                      } catch (_) {}

                      // 3. Auto-cleanup file PDF di Supabase Storage untuk menghemat kuota
                      unawaited(
                        PdfStorageService.cleanupSessionPdfs(_effectiveOrgId),
                      );

                      // 4. Kembali ke Beranda Guru
                      if (mounted) {
                        Navigator.pop(context, true);
                      }
                    },
                    icon: const Icon(Icons.stop_circle_rounded, size: 18, color: Colors.white),
                    label: Text(
                      'Akhiri Sesi (Tutup Kelas untuk Semua)',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                // 3. Lanjutkan Sesi
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: Text(
                      'Lanjutkan Sesi',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ]
            : [
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text(
                          'Tetap di Kelas',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          _heartbeatTimer?.cancel();
                          _heartbeatTimer = null;

                          // Broadcast leave via LiveKit data channel secara instan
                          _broadcastLivekitData({
                            '_event': 'student_interaction',
                            'action': 'leave',
                            'santri_name': widget.santriName,
                          });

                          SupabaseService.untrackStudentPresence(_effectiveOrgId);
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

                          Navigator.pop(dialogCtx);
                          Navigator.pop(context);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE11D48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        child: Text(
                          'Ya, Tinggalkan',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
      ),
    );
  }

  Widget _buildNetworkStatusBanner() {
    IconData icon;
    Color bgColor;
    Color borderColor;
    String title;
    String? subtitle;

    if (_isLocalReconnecting) {
      icon = Icons.wifi_off_rounded;
      bgColor = const Color(0xFFDC2626);
      borderColor = const Color(0xFFEF4444);
      title = 'Koneksi Internet Anda Terganggu';
      subtitle = 'Mencoba menghubungkan kembali ke ruang kelas...';
    } else if (_isTeacherReconnecting) {
      icon = Icons.hourglass_top_rounded;
      bgColor = const Color(0xFFD97706);
      borderColor = const Color(0xFFF59E0B);
      title = 'Koneksi Ustadz Terputus ($_teacherDisconnectedSeconds dtk)';
      subtitle = 'Menunggu Ustadz menyambung kembali. Anda dapat tetap membaca mushaf.';
    } else if (_isTeacherTemporaryAway) {
      icon = Icons.pause_circle_outline_rounded;
      bgColor = const Color(0xFF0284C7);
      borderColor = const Color(0xFF38BDF8);
      title = 'Ustadz Sedang Keluar Sementara';
      subtitle = 'Sesi kelas tetap aktif. Anda dapat melanjutkan membaca / muraja\'ah.';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      constraints: const BoxConstraints(maxWidth: 580),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor.withValues(alpha: 0.7), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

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
  // TOP HEADER BAR (RESPONSIVE GLASSMORPHISM)
  // ============================================================================
  Widget _buildTopHeader(BuildContext context) {
    final isHalaqoh = widget.classType == 'halaqoh';
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 400;

    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 14,
              vertical: isCompact ? 6 : 8,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.liveIndicator,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.liveIndicator.withValues(alpha: 0.6),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  ValueListenableBuilder<int>(
                    valueListenable: _sessionSecondsNotifier,
                    builder: (context, seconds, _) {
                      return Text(
                        'LIVE ${_formatDuration(seconds)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: isCompact ? 12 : 13,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 1,
                    height: 12,
                    color: Colors.white24,
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: isHalaqoh
                          ? AppColors.brandGold.withValues(alpha: 0.18)
                          : AppColors.brandMint.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: isHalaqoh
                            ? AppColors.brandGold.withValues(alpha: 0.35)
                            : AppColors.brandMint.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      isCompact
                          ? (isHalaqoh ? 'Halaqoh' : 'Private')
                          : (isHalaqoh ? 'Halaqoh (Maks 10)' : 'Private (Maks 1)'),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isHalaqoh ? AppColors.brandGold : AppColors.brandMint,
                      ),
                    ),
                  ),

                  // Button / Badge for Halaqoh:
                  if (isHalaqoh) ...[
                    if (widget.isGuru) ...[
                      const SizedBox(width: 7),
                      InkWell(
                        onTap: _showHalaqohRosterSheet,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                            ),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFD97706).withValues(alpha: 0.4),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.groups_rounded, size: 13, color: Colors.black),
                              const SizedBox(width: 4),
                              Text(
                                '${_halaqohRoster.length} Santri',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (_isSpotlightedByTeacher) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.brandGold,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.stars_rounded, size: 13, color: Colors.black),
                            const SizedBox(width: 4),
                            Text(
                              'Giliran Anda',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],

                  // Tombol Bagikan Link / Undang untuk Ustadz
                  if (widget.isGuru) ...[
                    const SizedBox(width: 7),
                    InkWell(
                      onTap: () {
                        ShareClassModal.show(
                          context,
                          orgId: _effectiveOrgId,
                          orgName: widget.orgName,
                          teacherName: widget.guruName,
                          classType: _effectiveClassType,
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24, width: 0.9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.share_rounded, size: 12.5, color: Colors.white70),
                            const SizedBox(width: 4),
                            Text(
                              'Undang',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // TAMPILAN STUDIO TALAQQI (SOLO GURU / DUAL PESERTA DENGAN MUSHAF)
  // ============================================================================
  Widget _buildTeacherMainStage(BuildContext context) {
    if (_isMushafOpen) {
      return _buildSplitMushafStage(context);
    }

    if (widget.classType == 'halaqoh') {
      // Halaqoh Mode:
      // Jika ada santri yang sedang dipanggil / tilawah -> Tampilkan Dual Stage (Ustadz & Santri Tilawah)
      if (_spotlightedStudentId != null || _spotlightedStudentName != null) {
        return _buildDualParticipantsStage(context);
      }
      // Jika TIDAK ada santri yang dipanggil:
      // Baik Ustadz, santri baru bergabung, maupun santri penyimak: HANYA tampilkan kamera/avatar Ustadz!
      return _buildSoloParticipantStage(context, isTeacher: true);
    }

    // Privat 1-on-1 Mode:
    // Jika Guru sedang sendiri di kelas (Murid belum masuk) -> Full Kamera Solo Guru
    if (widget.isGuru && !_isRemoteSantriOnline) {
      return _buildSoloParticipantStage(context, isTeacher: true);
    }

    // Jika Santri masuk sebelum Guru aktif -> Full Tampilan Solo Santri
    if (!widget.isGuru && !_isRemoteGuruLive) {
      return _buildSoloParticipantStage(context, isTeacher: false);
    }

    // Jika keduanya sudah masuk -> Dual-Participant Studio Berdampingan!
    return _buildDualParticipantsStage(context);
  }

  // ============================================================================
  // PANGGUNG SOLO (SATU PESERTA FULL SEBELUM LAWAN BICARA BERGABUNG)
  // ============================================================================
  Widget _buildSoloParticipantStage(BuildContext context, {required bool isTeacher}) {
    final isHalaqoh = widget.classType == 'halaqoh';
    final isStudentViewingTeacher = !widget.isGuru && isTeacher && _isRemoteGuruLive;
    final isCompactLandscape = MediaQuery.of(context).orientation == Orientation.landscape &&
        MediaQuery.of(context).size.height < 560;

    return Container(
      color: const Color(0xFF070B14),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            top: isCompactLandscape ? 44 : 60,
            bottom: isCompactLandscape
                ? 68
                : context.responsiveValue<double>(mobile: 88, tablet: 96),
            left: context.responsiveValue<double>(mobile: 12, tablet: 20),
            right: context.responsiveValue<double>(mobile: 12, tablet: 20),
          ),
          child: Stack(
            children: [
              // 1. Full Screen Participant Card (Kamera / Avatar Penuh)
              Positioned.fill(
                child: _buildParticipantCard(
                  context: context,
                  isTeacher: isTeacher,
                  isCompact: false,
                ),
              ),

              // 2. Floating Waiting / Halaqoh Status Pill
              Positioned(
                top: 14,
                right: 14,
                child: isStudentViewingTeacher
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.brandMint.withValues(alpha: 0.5),
                            width: 1.1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.headphones_rounded, size: 13, color: AppColors.brandMint),
                            const SizedBox(width: 6),
                            Text(
                              'Mode Menyimak',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      )
                    : isHalaqoh && widget.isGuru
                        ? InkWell(
                            onTap: _showHalaqohRosterSheet,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A).withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.brandGold.withValues(alpha: 0.6),
                                  width: 1.1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.groups_rounded, size: 13, color: AppColors.brandGold),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${_halaqohRoster.length} Santri Menyimak',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.brandGold.withValues(alpha: 0.5),
                                width: 1.1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 10,
                                  height: 10,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: AppColors.brandGold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isTeacher ? 'Menunggu Santri...' : 'Menunggu Ustadz...',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // PANGGUNG DUAL PESERTA (MODE REGULER / TANPA MUSHAF)
  // RESPONDIF DI HP & TABLET (LANDSCAPE & PORTRAIT)
  // ============================================================================
  Widget _buildDualParticipantsStage(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final orientation = MediaQuery.of(context).orientation;
        final isLandscape = orientation == Orientation.landscape ||
            constraints.maxWidth > constraints.maxHeight;
        final isCompactLandscape = isLandscape && MediaQuery.of(context).size.height < 560;

        return Container(
          color: const Color(0xFF070B14),
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                top: isCompactLandscape ? 44 : 60,
                bottom: isCompactLandscape
                    ? 68
                    : context.responsiveValue<double>(mobile: 88, tablet: 96),
                left: context.responsiveValue<double>(mobile: 12, tablet: 20),
                right: context.responsiveValue<double>(mobile: 12, tablet: 20),
              ),
              child: isLandscape
                  // Landscape: Dua Kartu Berdampingan (Kiri: Guru, Kanan: Santri)
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildParticipantCard(
                            context: context,
                            isTeacher: true,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _buildParticipantCard(
                            context: context,
                            isTeacher: false,
                          ),
                        ),
                      ],
                    )
                  // Portrait: Dua Kartu Bertingkat (Atas: Guru, Bawah: Santri)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildParticipantCard(
                            context: context,
                            isTeacher: true,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: _buildParticipantCard(
                            context: context,
                            isTeacher: false,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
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

  /// Menentukan apakah kartu ini mewakili user lokal (diri sendiri)
  bool _isSelfForRole({required bool isTeacher}) {
    if (isTeacher) {
      return widget.isGuru;
    } else {
      if (widget.classType == 'private') {
        return !widget.isGuru;
      } else {
        // Di Halaqoh: Hanya santri yang sedang di-spotlight yang bernilai 'isSelf'
        return !widget.isGuru && _isSpotlightedByTeacher;
      }
    }
  }

  /// Menentukan nama yang ditampilkan pada kartu
  String _getNameForRole({required bool isTeacher}) {
    if (isTeacher) {
      return widget.isGuru ? widget.guruName : _remoteGuruName;
    } else {
      if (widget.classType == 'private') {
        return !widget.isGuru ? widget.santriName : _remoteSantriName;
      } else {
        return _spotlightedStudentName ?? 'Santri';
      }
    }
  }

  /// Menentukan status aktif/tidaknya mikrofon untuk role
  bool _isMicActiveForRole({required bool isTeacher}) {
    if (isTeacher) {
      return widget.isGuru ? _isMicOn : _isRemoteGuruMicOn;
    } else {
      if (widget.classType == 'private') {
        return !widget.isGuru ? _isMicOn : _isRemoteSantriMicOn;
      } else {
        if (_spotlightedStudentId == null && _spotlightedStudentName == null) return false;
        if (!widget.isGuru && _isSpotlightedByTeacher) {
          return _isMicOn;
        }
        final targetKey = _normalizeParticipantKey(_spotlightedStudentId ?? _spotlightedStudentName ?? '');
        final p = _halaqohRoster[targetKey];
        return p?.isMicOn ?? _isRemoteSantriMicOn;
      }
    }
  }


  // ============================================================================
  // KARTU PESERTA TALAQQI (GURU / SANTRI)
  // ============================================================================
  Widget _buildParticipantCard({
    required BuildContext context,
    required bool isTeacher,
    bool isCompact = false,
  }) {
    final isSelf = _isSelfForRole(isTeacher: isTeacher);
    final name = _getNameForRole(isTeacher: isTeacher);
    final borderColor = isTeacher ? AppColors.brandGold : AppColors.brandMint;
    final isMicActive = _isMicActiveForRole(isTeacher: isTeacher);
    final videoTrack = _getVideoTrackForRole(isTeacher: isTeacher);

    final targetKey = _normalizeParticipantKey(_spotlightedStudentId ?? _spotlightedStudentName ?? '');
    final isHandRaised = !isTeacher &&
        (widget.isGuru
            ? (_halaqohRoster[targetKey]?.isHandRaised ?? _isRemoteSantriHandRaised)
            : (_isSpotlightedByTeacher ? _isHandRaised : false));

    return Container(
      key: ValueKey('card_${isTeacher ? "teacher" : "student"}'),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isMicActive
              ? borderColor.withValues(alpha: 0.85)
              : borderColor.withValues(alpha: 0.45),
          width: isMicActive ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isMicActive
                ? borderColor.withValues(alpha: 0.22)
                : Colors.black.withValues(alpha: 0.45),
            blurRadius: isMicActive ? 16 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18.5),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video / Camera / Avatar Background (LiveKit SFU Stream)
            if (videoTrack != null)
              _buildVideoTrackView(videoTrack, isMirror: isSelf, isTeacher: isTeacher)
            else
              _buildAvatarTile(
                isTeacher: isTeacher,
                name: name,
                isCompact: isCompact,
                isSelf: isSelf,
              ),

            // 2. Top Header Tag (Role Badge & Audio Status)
            Positioned(
              top: isCompact ? 6 : 10,
              left: isCompact ? 8 : 12,
              right: isCompact ? 8 : 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Role Badge
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 7 : 9,
                      vertical: isCompact ? 3 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: (isTeacher ? AppColors.brandGold : AppColors.brandMint)
                          .withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (isTeacher ? AppColors.brandGold : AppColors.brandMint)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isTeacher ? Icons.school_rounded : Icons.person_rounded,
                          size: isCompact ? 11 : 13,
                          color: isTeacher ? AppColors.brandGold : AppColors.brandMint,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isTeacher ? 'Ustadz' : (widget.classType == 'halaqoh' ? 'Santri Tilawah' : 'Santri'),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: isCompact ? 9.5 : 11,
                            fontWeight: FontWeight.w800,
                            color: isTeacher ? AppColors.brandGold : AppColors.brandMint,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Mic Status Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isMicActive
                              ? Icons.mic_rounded
                              : Icons.mic_off_rounded,
                          size: isCompact ? 12 : 14,
                          color: isMicActive
                              ? AppColors.brandMint
                              : Colors.redAccent,
                        ),
                        if (!isCompact) ...[
                          const SizedBox(width: 4),
                          Text(
                            isMicActive ? 'Audio HD' : 'Mute',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 3. Hand Raised Overlay for Student
            if (isHandRaised)
              Positioned(
                top: isCompact ? 36 : 42,
                right: isCompact ? 8 : 12,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 7 : 10,
                    vertical: isCompact ? 3 : 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD97706).withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.front_hand_rounded,
                          size: isCompact ? 12 : 14, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(
                        'Minta Ulang',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: isCompact ? 10 : 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 4. Bottom Name Bar
            Positioned(
              bottom: isCompact ? 6 : 10,
              left: isCompact ? 8 : 12,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: isCompact ? 3 : 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.liveIndicator,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: isCompact ? 10.5 : 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _buildNetworkQualityIndicator(
                      quality: isSelf
                          ? _localConnectionQuality
                          : (isTeacher
                              ? _remoteConnectionQuality
                              : (_halaqohRoster[targetKey]?.connectionQuality ?? _remoteConnectionQuality)),
                      height: isCompact ? 9 : 11,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkQualityIndicator({
    required ConnectionQuality quality,
    double height = 12.0,
    bool showLabel = false,
  }) {
    Color activeColor;
    int activeBars;
    String label;

    switch (quality) {
      case ConnectionQuality.excellent:
        activeColor = const Color(0xFF10B981);
        activeBars = 3;
        label = 'Bagus';
        break;
      case ConnectionQuality.good:
        activeColor = const Color(0xFFF59E0B);
        activeBars = 2;
        label = 'Sedang';
        break;
      case ConnectionQuality.poor:
        activeColor = const Color(0xFFEF4444);
        activeBars = 1;
        label = 'Lemah';
        break;
      case ConnectionQuality.lost:
        activeColor = const Color(0xFFEF4444);
        activeBars = 0;
        label = 'Terputus';
        break;
      case ConnectionQuality.unknown:
        activeColor = const Color(0xFF10B981);
        activeBars = 3;
        label = 'Stabil';
        break;
    }

    final barWidth = (height * 0.24).clamp(2.0, 3.5);
    final spacing = (height * 0.16).clamp(1.5, 2.5);

    final barsWidget = Tooltip(
      message: 'Kualitas Jaringan: $label',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: barWidth,
            height: height * 0.45,
            decoration: BoxDecoration(
              color: activeBars >= 1 ? activeColor : Colors.white24,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          SizedBox(width: spacing),
          Container(
            width: barWidth,
            height: height * 0.72,
            decoration: BoxDecoration(
              color: activeBars >= 2 ? activeColor : Colors.white24,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          SizedBox(width: spacing),
          Container(
            width: barWidth,
            height: height,
            decoration: BoxDecoration(
              color: activeBars >= 3 ? activeColor : Colors.white24,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ],
      ),
    );

    if (!showLabel) {
      return barsWidget;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        barsWidget,
        const SizedBox(width: 5),
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: (height * 0.9).clamp(9.5, 12.0),
            fontWeight: FontWeight.w700,
            color: activeColor,
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarTile({
    required bool isTeacher,
    required String name,
    required bool isCompact,
    required bool isSelf,
  }) {
    final isReconnecting = isTeacher && _isTeacherReconnecting;
    final avatarSize = isCompact ? 36.0 : 72.0;
    final primaryColor = isReconnecting
        ? const Color(0xFFF59E0B)
        : (isTeacher ? AppColors.brandGold : AppColors.brandMint);

    return Container(
      color: isReconnecting
          ? const Color(0xFF261806)
          : (isTeacher ? const Color(0xFF131F37) : const Color(0xFF0D252E)),
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 12, vertical: isCompact ? 4 : 8),
      child: Center(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      primaryColor,
                      primaryColor.withValues(alpha: 0.7),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.35),
                      blurRadius: isCompact ? 10 : 18,
                      spreadRadius: 1,
                    ),
                  ],
                  border: Border.all(
                    color: isReconnecting ? const Color(0xFFF59E0B) : Colors.white,
                    width: isReconnecting ? 2.5 : 2.0,
                  ),
                ),
                child: Center(
                  child: Icon(
                    isReconnecting
                        ? Icons.hourglass_top_rounded
                        : (isTeacher ? Icons.school_rounded : Icons.person_rounded),
                    size: avatarSize * 0.50,
                    color: Colors.white,
                  ),
                ),
              ),
              SizedBox(height: isCompact ? 4 : 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: isCompact ? 11 : 14.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildNetworkQualityIndicator(
                    quality: isSelf
                        ? _localConnectionQuality
                        : (isTeacher
                            ? _remoteConnectionQuality
                            : (_halaqohRoster[_normalizeParticipantKey(_spotlightedStudentId ?? _spotlightedStudentName ?? name)]?.connectionQuality ?? _remoteConnectionQuality)),
                    height: isCompact ? 10 : 13,
                  ),
                ],
              ),
              SizedBox(height: isCompact ? 1 : 3),
              Text(
                isSelf
                    ? (_isLivekitConnected ? 'Kamera Nonaktif' : 'Menghubungkan...')
                    : (isTeacher
                        ? (_isTeacherReconnecting
                            ? 'Terputus • $_teacherDisconnectedSeconds dtk'
                            : (_isTeacherTemporaryAway
                                ? 'Keluar Sementara'
                                : (_isRemoteGuruLive
                                    ? (_isRemoteGuruCameraOn ? 'Kamera Aktif' : 'Audio Live')
                                    : 'Menunggu Ustadz...')))
                        : (widget.classType == 'halaqoh'
                            ? (_spotlightedStudentId != null ? 'Giliran Tilawah' : 'Menyimak')
                            : (_isRemoteSantriOnline
                                ? (_isRemoteSantriCameraOn ? 'Kamera Aktif' : 'Santri Terhubung')
                                : 'Menunggu Santri...'))),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: isCompact ? 9.5 : 11,
                  fontWeight: isReconnecting ? FontWeight.w800 : FontWeight.w600,
                  color: isReconnecting ? const Color(0xFFFBBF24) : primaryColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // PANGGUNG MUSHAF & PAPAN TULIS SPLIT-SCREEN (DUAL PESERTA + KANVAS ANOTASI)
  // RESPONDIF DI SEMUA LAYAR: TABLET (LANDSCAPE/PORTRAIT) & SMARTPHONE
  // ============================================================================
  Widget _buildSplitMushafStage(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final orientation = MediaQuery.of(context).orientation;
        final isLandscape = orientation == Orientation.landscape ||
            constraints.maxWidth > constraints.maxHeight;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Stage Konten (Landscape / Portrait)
            if (isLandscape)
              _buildLandscapeSplitMushafStage(context, constraints)
            else
              _buildPortraitSplitMushafStage(context, constraints),

            // 2. Banner Indikator Mode Coret Aktif (Hanya saat guru mengaktifkan mode coret)
            if (widget.isGuru && _isDrawingActive)
              Positioned(
                top: 56,
                left: 16,
                right: 16,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD97706).withValues(alpha: 0.5),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.edit_rounded,
                            size: 14, color: Colors.black),
                        const SizedBox(width: 6),
                        Text(
                          'Mode Coret Aktif',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: () => setState(() => _isDrawingActive = false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.pan_tool_alt_rounded,
                                    size: 11, color: Colors.black),
                                const SizedBox(width: 3),
                                Text(
                                  'Mode Scroll',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // 3. Floating Annotation Toolbar untuk Guru (Terletak Rapi di Pojok Kanan Bawah agar Tidak Menutupi Teks Quran)
            if (widget.isGuru)
              Positioned(
                bottom: (isLandscape && MediaQuery.of(context).size.height < 560)
                    ? 58
                    : (constraints.maxWidth < 520 ? 82 : 88),
                right: 14,
                child: AnnotationToolbar(
                  activeTool: _activeAnnotationTool,
                  activeColor: _activeAnnotationColor,
                  canvasMode: _canvasMode,
                  canUndo: _canvasMode == TalaqqiCanvasMode.whiteboard
                      ? _drawingStrokes.any((s) => s.ayahNumber == null)
                      : _drawingStrokes.any((s) => s.surahNumber == _currentSurahNumber),
                  isDrawingActive: _isDrawingActive,
                  isStrokesVisible: _isStrokesVisible,
                  onToolChanged: (tool) =>
                      setState(() => _activeAnnotationTool = tool),
                  onColorChanged: (color) =>
                      setState(() => _activeAnnotationColor = color),
                  onModeChanged: (mode) => _setCanvasMode(mode),
                  onUndo: _undoLastStroke,
                  onClearAll: _clearAllStrokes,
                  onToggleDrawing: () =>
                      setState(() => _isDrawingActive = !_isDrawingActive),
                  onToggleStrokesVisibility: () =>
                      setState(() => _isStrokesVisible = !_isStrokesVisible),
                ),
              ),

            // 4. Live Anotasi / Whiteboard Badge untuk Santri (Non-Intrusive Pojok Kanan Bawah)
            if (!widget.isGuru &&
                _isMushafOpen &&
                (_drawingStrokes.isNotEmpty ||
                    _canvasMode == TalaqqiCanvasMode.whiteboard))
              Positioned(
                bottom: (isLandscape && MediaQuery.of(context).size.height < 560)
                    ? 58
                    : 84,
                right: 14,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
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
                            _canvasMode == TalaqqiCanvasMode.whiteboard
                                ? Icons.draw_rounded
                                : Icons.border_color_rounded,
                            size: 14,
                            color: AppColors.brandGold,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _canvasMode == TalaqqiCanvasMode.whiteboard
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
                ),
              ),
          ],
        );
      },
    );
  }

  // --- A. TAMPILAN TABLET / LANDSCAPE (KIRI: 2 KARTU PESERTA BERTINGKAT, KANAN: KONTEN KANVAS) ---
  Widget _buildLandscapeSplitMushafStage(
      BuildContext context, BoxConstraints constraints) {
    final isCompactLandscape = MediaQuery.of(context).size.height < 560;
    final cameraPanelWidth =
        (constraints.maxWidth * 0.30).clamp(200.0, 320.0);

    return Container(
      color: const Color(0xFF070B14),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            top: isCompactLandscape ? 44 : 56,
            bottom: isCompactLandscape ? 68 : 84, // Spacing for bottom control dock
            left: 14,
            right: 14,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. SISI KIRI: KARTU PESERTA (SOLO GURU / DUAL GURU & SANTRI)
              SizedBox(
                width: cameraPanelWidth,
                child: (widget.classType == 'halaqoh')
                    ? (_spotlightedStudentId == null && _spotlightedStudentName == null)
                        ? _buildParticipantCard(
                            context: context,
                            isTeacher: true,
                            isCompact: true,
                          )
                        : Column(
                            children: [
                              Expanded(
                                child: _buildParticipantCard(
                                  context: context,
                                  isTeacher: true,
                                  isCompact: true,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Expanded(
                                child: _buildParticipantCard(
                                  context: context,
                                  isTeacher: false,
                                  isCompact: true,
                                ),
                              ),
                            ],
                          )
                    : (widget.isGuru && !_isRemoteSantriOnline)
                        ? _buildParticipantCard(
                            context: context,
                            isTeacher: true,
                            isCompact: true,
                          )
                        : (!widget.isGuru &&
                                !_isRemoteGuruLive &&
                                !_isTeacherReconnecting &&
                                !_isTeacherTemporaryAway)
                            ? _buildParticipantCard(
                                context: context,
                                isTeacher: false,
                                isCompact: true,
                              )
                            : Column(
                                children: [
                                  Expanded(
                                    child: _buildParticipantCard(
                                      context: context,
                                      isTeacher: true,
                                      isCompact: true,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Expanded(
                                    child: _buildParticipantCard(
                                      context: context,
                                      isTeacher: false,
                                      isCompact: true,
                                    ),
                                  ),
                                ],
                              ),
              ),

              const SizedBox(width: 14),

              // 2. SISI KANAN: MUSHAF AL-QUR'AN, PAPAN TULIS, ATAU PDF
              Expanded(
                child: Column(
                  children: [
                    if (_canvasMode != TalaqqiCanvasMode.pdf)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: _canvasMode == TalaqqiCanvasMode.whiteboard
                              ? _buildWhiteboardSubHeader()
                              : _buildMushafSubHeader(),
                        ),
                      ),
                    if (_canvasMode != TalaqqiCanvasMode.pdf)
                      const SizedBox(height: 8),
                    Expanded(
                      child: _canvasMode == TalaqqiCanvasMode.pdf
                          ? _buildPdfViewerStage(context)
                          : (_canvasMode == TalaqqiCanvasMode.whiteboard
                              ? _buildWhiteboardContent(context)
                              : _buildMushafWithDrawingCanvas(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- B. TAMPILAN HP / PORTRAIT TABLET (ATAS: MINI PESERTA, BAWAH: KONTEN KANVAS) ---
  Widget _buildPortraitSplitMushafStage(
      BuildContext context, BoxConstraints constraints) {
    return Container(
      color: const Color(0xFF070B14),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 52),

            // Top Participants Bar (Solo Guru atau Dual Berdampingan)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: SizedBox(
                height: 112,
                child: (widget.classType == 'halaqoh')
                    ? (_spotlightedStudentId == null && _spotlightedStudentName == null)
                        ? _buildParticipantCard(
                            context: context,
                            isTeacher: true,
                            isCompact: true,
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: _buildParticipantCard(
                                  context: context,
                                  isTeacher: true,
                                  isCompact: true,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildParticipantCard(
                                  context: context,
                                  isTeacher: false,
                                  isCompact: true,
                                ),
                              ),
                            ],
                          )
                    : (widget.isGuru && !_isRemoteSantriOnline)
                        ? _buildParticipantCard(
                            context: context,
                            isTeacher: true,
                            isCompact: true,
                          )
                        : (!widget.isGuru &&
                                !_isRemoteGuruLive &&
                                !_isTeacherReconnecting &&
                                !_isTeacherTemporaryAway)
                            ? _buildParticipantCard(
                                context: context,
                                isTeacher: false,
                                isCompact: true,
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: _buildParticipantCard(
                                      context: context,
                                      isTeacher: true,
                                      isCompact: true,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _buildParticipantCard(
                                      context: context,
                                      isTeacher: false,
                                      isCompact: true,
                                    ),
                                  ),
                                ],
                              ),
              ),
            ),

            if (_canvasMode != TalaqqiCanvasMode.pdf)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: _canvasMode == TalaqqiCanvasMode.whiteboard
                        ? _buildWhiteboardSubHeader()
                        : _buildMushafSubHeader(),
                  ),
                ),
              ),

            // Content Area: Mushaf dengan Layer Coretan, Papan Tulis, atau PDF
            Expanded(
              child: _canvasMode == TalaqqiCanvasMode.pdf
                  ? _buildPdfViewerStage(context)
                  : (_canvasMode == TalaqqiCanvasMode.whiteboard
                      ? _buildWhiteboardContent(context)
                      : _buildMushafWithDrawingCanvas(context)),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================================
  // KANVAS MUSHAF DENGAN LAYER ANOTASI TER-NORMALISASI (100% IDENTIK ANTAR-DEVICE)
  // ============================================================================
  Widget _buildMushafWithDrawingCanvas(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF0C1322),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white12, width: 1.0),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: _buildVersesListView(context),
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // KANVAS PAPAN TULIS DIGITAL (WHITEBOARD HALAQOH)
  // ============================================================================
  Widget _buildWhiteboardContent(BuildContext context) {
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
              painter: _WhiteboardGridPainter(),
            ),

            // Header Badge Papan Tulis
            Positioned(
              top: 10,
              left: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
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
                    const Icon(Icons.draw_rounded,
                        size: 13, color: AppColors.brandGold),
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
              valueListenable: _canvasUpdateNotifier,
              builder: (context, _, __) {
                return InteractiveDrawingCanvas(
                  strokes: _drawingStrokes.where((s) => s.ayahNumber == null).toList(),
                  currentStroke: _currentDrawingStroke?.ayahNumber == null ? _currentDrawingStroke : null,
              laserData: (_activeLaserData != null && _activeLaserData!.isActive && _activeLaserData!.ayahNumber == null)
                  ? _activeLaserData
                  : null,
              isInteractive: widget.isGuru && _isDrawingActive,
              isVisible: _isStrokesVisible,
              currentTool: _activeAnnotationTool,
              selectedColor: _activeAnnotationColor,
              onStrokeStart: _onStrokeStart,
              onStrokeUpdate: _onStrokeUpdate,
              onStrokeEnd: _onStrokeEnd,
              onStrokeErased: _onStrokeErased,
                  onLaserPointerMoved: _onLaserMoved,
                  onLaserPointerEnded: _onLaserEnded,
                );
              },
            ),
          ],
        ),
      ),
    );
  }



  Widget _buildMushafSubHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.brandGold.withValues(alpha: 0.35),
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
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.brandGold,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$_currentSurahNumber',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    'Surah $_currentSurahName',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '(${_currentVerses.length} Ayat)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10.5,
                    color: AppColors.brandMint,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Font Resizer (Khusus Ustadz / Guru)
              if (widget.isGuru) ...[
                InkWell(
                  onTap: () => _updateMushafFontSize((_mushafFontSizeMultiplier - 0.1).clamp(0.8, 1.8)),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('A-', style: GoogleFonts.plusJakartaSans(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: () => _updateMushafFontSize((_mushafFontSizeMultiplier + 0.1).clamp(0.8, 1.8)),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('A+', style: GoogleFonts.plusJakartaSans(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _openMushafSelector,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.brandGold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.brandGold.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.swap_horiz_rounded, size: 13, color: AppColors.brandGold),
                        const SizedBox(width: 3),
                        Text(
                          'Ganti Surah',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.brandGold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: _closeMushafOrWhiteboard,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.close_rounded, size: 14, color: Colors.white70),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }



  Widget _buildWhiteboardSubHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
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
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.draw_rounded, size: 14, color: AppColors.brandGold),
              const SizedBox(width: 6),
              Text(
                'Papan Tulis Halaqoh Real-time',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          if (widget.isGuru)
            InkWell(
              onTap: _clearAllStrokes,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.delete_sweep_rounded, size: 13, color: Colors.redAccent),
                    const SizedBox(width: 4),
                    Text(
                      'Bersihkan',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }



  Widget _buildVersesListView(BuildContext context) {
    if (_isLoadingVerses) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.brandGold),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth;
        _recalculateAyahHeights(cardWidth);
        final scale = cardWidth / kVirtualMushafWidth;
        final virtualFontSize = 27.0 * _mushafFontSizeMultiplier;

        return ListView.builder(
          controller: _mushafScrollController,
          physics: widget.isGuru
              ? const BouncingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            left: 12,
            right: 12,
            top: 10,
            bottom: (MediaQuery.of(context).orientation == Orientation.landscape)
                ? 68
                : (widget.isGuru ? 84 : 80), // Dynamic spacing for bottom control dock
          ),
          itemCount: _currentVerses.length,
          itemBuilder: (context, index) {
            final ayat = _currentVerses[index];
            final virtualHeight = (index < _cachedVirtualAyahHeights.length)
                ? _cachedVirtualAyahHeights[index]
                : 120.0;
            final physicalHeight = virtualHeight * scale;

            final ayatStrokes = _drawingStrokes
                .where((s) =>
                    s.surahNumber == _currentSurahNumber &&
                    s.ayahNumber == ayat.ayat)
                .toList();
            final currentStrokeIsForThisAyah = _currentDrawingStroke?.surahNumber == _currentSurahNumber &&
                _currentDrawingStroke?.ayahNumber == ayat.ayat;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              width: cardWidth,
              height: physicalHeight,
              child: FittedBox(
                fit: BoxFit.fill,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: kVirtualMushafWidth,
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: kVirtualHorizontalPadding,
                              vertical: kVirtualVerticalPadding,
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
                            child: ValueListenableBuilder<int>(
                              valueListenable: _canvasUpdateNotifier,
                              builder: (context, _, __) {
                                return InteractiveDrawingCanvas(
                                  strokes: ayatStrokes,
                                  currentStroke: currentStrokeIsForThisAyah ? _currentDrawingStroke : null,
                              laserData: (_activeLaserData != null &&
                                      _activeLaserData!.isActive &&
                                      (_activeLaserData!.surahNumber == null ||
                                          _activeLaserData!.surahNumber == _currentSurahNumber) &&
                                      _activeLaserData!.ayahNumber == ayat.ayat)
                                  ? _activeLaserData
                                  : null,
                              isInteractive: widget.isGuru && _isDrawingActive,
                              isVisible: _isStrokesVisible,
                              currentTool: _activeAnnotationTool,
                              selectedColor: _activeAnnotationColor,
                              ayahNumber: ayat.ayat,
                              surahNumber: _currentSurahNumber,
                              onStrokeStart: (stroke) {
                                final newStroke = stroke.copyWith(
                                  ayahNumber: ayat.ayat,
                                  surahNumber: _currentSurahNumber,
                                );
                                _onStrokeStart(newStroke);
                              },
                              onStrokeUpdate: (stroke) {
                                final newStroke = stroke.copyWith(
                                  ayahNumber: ayat.ayat,
                                  surahNumber: _currentSurahNumber,
                                );
                                _onStrokeUpdate(newStroke);
                              },
                              onStrokeEnd: (stroke) {
                                final newStroke = stroke.copyWith(
                                  ayahNumber: ayat.ayat,
                                  surahNumber: _currentSurahNumber,
                                );
                                _onStrokeEnd(newStroke);
                              },
                              onStrokeErased: _onStrokeErased,
                              onLaserPointerMoved: _onLaserMoved,
                                  onLaserPointerEnded: _onLaserEnded,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================================
  // LIVEKIT VIDEO TRACK RENDERER (FULL SFU STREAM TATAP MUKA LIVE)
  // ============================================================================
  Widget _buildVideoTrackView(VideoTrack track, {bool isMirror = false, required bool isTeacher}) {
    // Gunakan GlobalKey stabil berbasis peran (Guru vs Murid) agar widget
    // tidak pernah dihancurkan dan dibuat ulang (dispose & re-init) saat
    // berpindah antar layout (misal: dari Solo Stage ke Dual Stage di Halaqoh).
    // Di Web, unmount memusnahkan elemen HTML <video> dan memicu kedip hitam (flicker).
    final videoKey = isTeacher ? _teacherVideoKey : _studentVideoKey;
    Widget videoWidget = VideoTrackRenderer(
      track,
      key: videoKey,
      fit: VideoViewFit.contain,
    );

    if (isMirror) {
      videoWidget = Transform(
        alignment: Alignment.center,
        transform: Matrix4.rotationY(math.pi),
        child: videoWidget,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child: Container(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            color: const Color(0xFF070B14),
            child: Center(
              child: videoWidget,
            ),
          ),
        );
      },
    );
  }

  // ============================================================================
  // BOTTOM CALL CONTROL DOCK (PREMIUM UNIFORM EQUAL-SIZED BUTTONS)
  // ============================================================================
  // ============================================================================
  // BOTTOM CALL CONTROL DOCK (STREAMLINED SINGLE-ROW ALA ZOOM & GOOGLE MEET)
  // RESPONSIVE, ERGONOMIC, NON-OBTRUSIVE & ANTI-BLOCKING KAMERA
  // ============================================================================
  Widget _buildCallControls(BuildContext context) {
    final orientation = MediaQuery.of(context).orientation;
    final isLandscape = orientation == Orientation.landscape;
    final screenHeight = MediaQuery.of(context).size.height;
    final isCompactLandscape = isLandscape && screenHeight < 560;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isCompactLandscape ? 8 : 10,
            vertical: isCompactLandscape ? 5 : 7,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.18),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.60),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              // 1. Tombol Mikrofon (Mute / Unmute)
              Expanded(
                child: _buildUniformControlButton(
                  icon: _isMicOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                  label: _isMicOn ? 'Mic On' : 'Mute',
                  isActive: _isMicOn,
                  activeColor: AppColors.brandMint,
                  activeGradient: const LinearGradient(
                    colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  onTap: _toggleMic,
                ),
              ),
              const SizedBox(width: 5),

              // 2. Tombol Kamera (On / Off)
              if (widget.isGuru || widget.classType != 'halaqoh' || _isSpotlightedByTeacher) ...[
                Expanded(
                  child: _buildUniformControlButton(
                    icon: _isCameraLoading
                        ? Icons.hourglass_top_rounded
                        : (_isCameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded),
                    label: _isCameraLoading
                        ? 'Buka...'
                        : (_isCameraOn ? 'Kamera' : 'Cam Off'),
                    isActive: _isCameraOn,
                    activeColor: AppColors.brandTeal,
                    activeGradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF38BDF8)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    onTap: _toggleCamera,
                  ),
                ),
                const SizedBox(width: 5),
              ],

              // 3. Tombol Tengah:
              //    - Untuk Guru: Selector Alat Ajar (Mushaf / Papan Tulis / Kitab PDF)
              //    - Untuk Santri: Angkat Tangan / Tanya Ulang
              if (widget.isGuru) ...[
                Expanded(
                  child: _buildUniformControlButton(
                    icon: _isMushafOpen
                        ? (_canvasMode == TalaqqiCanvasMode.pdf
                            ? Icons.picture_as_pdf_rounded
                            : (_canvasMode == TalaqqiCanvasMode.whiteboard
                                ? Icons.draw_rounded
                                : Icons.menu_book_rounded))
                        : Icons.auto_stories_rounded,
                    label: _isMushafOpen
                        ? (_canvasMode == TalaqqiCanvasMode.pdf
                            ? (_sessionPdfs.length > 1 ? 'Kitab (${_sessionPdfs.length})' : 'Kitab')
                            : (_canvasMode == TalaqqiCanvasMode.whiteboard
                                ? 'Papan'
                                : 'Mushaf'))
                        : 'Alat Ajar',
                    isActive: _isMushafOpen,
                    activeColor: _canvasMode == TalaqqiCanvasMode.pdf
                        ? const Color(0xFF38BDF8)
                        : (_canvasMode == TalaqqiCanvasMode.whiteboard
                            ? AppColors.brandTeal
                            : AppColors.brandGold),
                    activeGradient: _isMushafOpen
                        ? (_canvasMode == TalaqqiCanvasMode.pdf
                            ? const LinearGradient(
                                colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              )
                            : (_canvasMode == TalaqqiCanvasMode.whiteboard
                                ? const LinearGradient(
                                    colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  )
                                : const LinearGradient(
                                    colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  )))
                        : null,
                    onTap: () => _showTeachingToolsSheet(context),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: _buildUniformControlButton(
                    icon: Icons.front_hand_rounded,
                    label: _isHandRaised ? 'Turunkan' : 'Tanya/Ulang',
                    isActive: _isHandRaised,
                    activeColor: AppColors.brandGold,
                    activeGradient: const LinearGradient(
                      colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    onTap: _toggleHandRaise,
                  ),
                ),
              ],
              const SizedBox(width: 5),

              // 4. Tombol Speaker / Headset
              Expanded(
                child: _buildUniformControlButton(
                  icon: _isSpeakerOn ? Icons.volume_up_rounded : Icons.headphones_rounded,
                  label: _isSpeakerOn ? 'Speaker' : 'Headset',
                  isActive: true,
                  activeColor: _isSpeakerOn ? AppColors.brandGold : AppColors.brandMint,
                  activeGradient: _isSpeakerOn
                      ? const LinearGradient(
                          colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        )
                      : const LinearGradient(
                          colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                  onTap: _toggleSpeaker,
                ),
              ),
              const SizedBox(width: 6),
              Container(width: 1, height: 24, color: Colors.white24),
              const SizedBox(width: 6),

              const SizedBox(width: 6),
              
              // 4b. Tombol PiP (Picture in Picture)
              Expanded(
                child: _buildUniformControlButton(
                  icon: Icons.picture_in_picture_alt_rounded,
                  label: 'Mengambang',
                  isActive: true,
                  activeColor: AppColors.brandGold,
                  activeGradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFFA78BFA)], // Purple gradient
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  onTap: () => PipHelper.enterPipMode(),
                ),
              ),
              const SizedBox(width: 6),

              // 5. Tombol Akhiri / Keluar Kelas (Merah)
              Expanded(
                child: _buildUniformControlButton(
                  icon: Icons.call_end_rounded,
                  label: widget.isGuru ? 'Selesai' : 'Keluar',
                  isActive: true,
                  activeColor: const Color(0xFFE11D48),
                  activeGradient: const LinearGradient(
                    colors: [Color(0xFFE11D48), Color(0xFFBE123C)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  onTap: _confirmEndCall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Modal Bottom Sheet untuk Pemilihan Media Belajar Guru (Mushaf, Whiteboard, Kitab PDF)
  void _showTeachingToolsSheet(BuildContext context) {
    _onUserInteracted();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(Icons.auto_stories_rounded, color: AppColors.brandGold, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      'Pilih Media & Alat Belajar',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 1. Mushaf Al-Qur'an
                _buildToolOptionCard(
                  title: 'Mushaf Al-Qur\'an',
                  subtitle: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf
                      ? 'Sedang Aktif (Surah $_currentSurahName)'
                      : 'Buka Surah & Ayat untuk tilawah bersama',
                  icon: Icons.menu_book_rounded,
                  iconColor: AppColors.brandGold,
                  isActive: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
                  onTap: () {
                    Navigator.pop(ctx);
                    _openMushafSelector();
                  },
                ),
                const SizedBox(height: 8),

                // 2. Papan Tulis Digital
                _buildToolOptionCard(
                  title: 'Papan Tulis Digital',
                  subtitle: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard
                      ? 'Sedang Aktif (Kanvas Kosong)'
                      : 'Coret & jelaskan kaidah tajwid / catatan bebas',
                  icon: Icons.draw_rounded,
                  iconColor: AppColors.brandTeal,
                  isActive: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _isDrawingActive = true);
                    _setCanvasMode(TalaqqiCanvasMode.whiteboard);
                  },
                ),
                const SizedBox(height: 8),

                // 3. Kitab PDF
                _buildToolOptionCard(
                  title: _sessionPdfs.isNotEmpty
                      ? (_sessionPdfs.length > 1 ? 'Kitab PDF (${_sessionPdfs.length} File)' : 'Kitab PDF')
                      : 'Kitab PDF (Belum Diunggah)',
                  subtitle: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf
                      ? 'Sedang Aktif (${_activePdf?.fileName ?? "Dokumen"})'
                      : (_sessionPdfs.isNotEmpty
                          ? 'Buka modul / kitab yang telah diunggah'
                          : 'Unggah file PDF saat membuat kelas'),
                  icon: Icons.picture_as_pdf_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  isActive: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.pdf,
                  isDisabled: _sessionPdfs.isEmpty,
                  onTap: () {
                    Navigator.pop(ctx);
                    if (_sessionPdfs.isNotEmpty) {
                      _togglePdfMode();
                    }
                  },
                ),
                const SizedBox(height: 8),

                // 4. Tutup Media / Mode Tatap Muka Penuh
                if (_isMushafOpen) ...[
                  _buildToolOptionCard(
                    title: 'Tutup Media Belajar',
                    subtitle: 'Kembali ke mode tatap muka kamera penuh',
                    icon: Icons.fullscreen_rounded,
                    iconColor: const Color(0xFFF43F5E),
                    isActive: false,
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(ctx);
                      _closeMushafOrWhiteboard();
                    },
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Card Pilihan Media Belajar di Modal Bottom Sheet
  Widget _buildToolOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool isActive,
    required VoidCallback onTap,
    bool isDisabled = false,
    bool isDestructive = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isDisabled ? null : onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isActive
                ? iconColor.withValues(alpha: 0.15)
                : (isDestructive ? const Color(0xFFF43F5E).withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? iconColor.withValues(alpha: 0.6)
                  : (isDestructive ? const Color(0xFFF43F5E).withValues(alpha: 0.4) : Colors.white.withValues(alpha: 0.1)),
              width: isActive ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (isDisabled ? Colors.white24 : iconColor).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: isDisabled ? Colors.white38 : iconColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        color: isDisabled ? Colors.white38 : (isDestructive ? const Color(0xFFFDA4AF) : Colors.white),
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        color: isDisabled ? Colors.white24 : Colors.white60,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isActive)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: iconColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, color: Colors.white, size: 13),
                )
              else if (!isDisabled)
                const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUniformControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required Color activeColor,
    LinearGradient? activeGradient,
    required VoidCallback onTap,
    double? height,
  }) {
    final isCompactLandscape = MediaQuery.of(context).orientation == Orientation.landscape &&
        MediaQuery.of(context).size.height < 560;
    final buttonHeight = height ?? (isCompactLandscape ? 42.0 : 48.0);
    final iconSize = isCompactLandscape ? 16.0 : 18.0;
    final fontSize = isCompactLandscape ? 8.5 : 9.5;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: buttonHeight,
          decoration: BoxDecoration(
            gradient: isActive ? activeGradient : null,
            color: isActive
                ? null
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? activeColor.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.12),
              width: 1.1,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: iconSize,
                color: isActive ? Colors.white : Colors.white70,
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      color: isActive ? Colors.white : Colors.white70,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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

