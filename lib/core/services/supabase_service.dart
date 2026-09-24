import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'device_service.dart';

class SupabaseService {
  static SupabaseClient? _client;
  static bool _isInitialized = false;

  static const String defaultSupabaseUrl = 'https://gfcvvldfftnjkywfpkey.supabase.co';
  static const String defaultAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImdmY3Z2bGRmZnRuamt5d2Zwa2V5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODgyNDMwMDQsImV4cCI6MjEwMzgxOTAwNH0.kZU31m77De0WlCWCz78TbjDBwjdXCCmfov3gdDazHoM';

  static SupabaseClient get client {
    if (_client == null) {
      throw Exception('SupabaseService belum diinisialisasi!');
    }
    return _client!;
  }

  static bool get isInitialized => _isInitialized;

  /// Inisialisasi Supabase
  static Future<void> initialize({String? customUrl, String? customAnonKey}) async {
    final prefs = await SharedPreferences.getInstance();
    final url = customUrl ?? prefs.getString('wasl_cfg_supabase_url') ?? defaultSupabaseUrl;
    final key = customAnonKey ?? prefs.getString('wasl_cfg_supabase_key') ?? defaultAnonKey;

    try {
      if (url.startsWith('http') && !url.contains('dummy') && !url.contains('demo')) {
        await Supabase.initialize(
          url: url,
          // ignore: deprecated_member_use
          anonKey: key,
        );
        _client = Supabase.instance.client;
        _isInitialized = true;
        debugPrint('[Wasl] Supabase Cloud terhubung: $url');
      } else {
        _isInitialized = false;
        debugPrint('[Wasl] Supabase berjalan dalam mode Mock/Offline.');
      }
    } catch (e) {
      // Jika sudah terinisialisasi sebelumnya, sambungkan client
      try {
        _client = Supabase.instance.client;
        _isInitialized = true;
        debugPrint('[Wasl] Supabase instance sudah terpasang.');
      } catch (_) {
        _isInitialized = false;
        debugPrint('[Wasl] Gagal inisialisasi Supabase: $e');
      }
    }
  }

  // ============================================================================
  // PRIVACY-FIRST ACTIVATION (Zero Personal Data Sent To Database)
  // ============================================================================

  /// Aktivasi Guru (Memeriksa kuota & mengikat Device ID anonim)
  static Future<Map<String, dynamic>> activateTeacher({
    required String teacherCode,
    required String displayName,
  }) async {
    final deviceId = await DeviceService.getUniqueDeviceId();

    if (_isInitialized && _client != null) {
      try {
        final response = await _client!.rpc('activate_teacher_rpc', params: {
          'p_teacher_code': teacherCode.trim().toUpperCase(),
          'p_device_id': deviceId,
        });

        final result = response is String ? jsonDecode(response) : response;
        if (result['success'] == true) {
          await _saveLocalUserSession(
            orgId: result['org_id'] ?? '',
            orgName: result['org_name'] ?? 'Lembaga Wasl',
            orgType: result['org_type'] ?? 'lembaga',
            packageType: result['package_type'] ?? 'personal',
            role: 'ustadz',
            displayName: displayName,
          );
        }
        return Map<String, dynamic>.from(result);
      } catch (e) {
        debugPrint('RPC error: $e');
        return {'success': false, 'message': 'Koneksi database gagal: $e'};
      }
    }

    // Mock Offline Mode (Deterministic Fallback based on Code/Org)
    await Future.delayed(const Duration(milliseconds: 400));
    final cleanCode = teacherCode.trim().toUpperCase();
    if (cleanCode.startsWith('GURU-') || cleanCode.length >= 6) {
      String derivedOrgName = 'Abu Salahuddin';
      String derivedPkg = 'personal';
      String derivedOrgId = '0c130f47-de59-4a68-bb35-fa85758b1ceb';

      if (cleanCode.contains('ADIMAS')) {
        derivedOrgName = 'Abu Salahuddin';
        derivedPkg = 'trial_3_days';
        derivedOrgId = '0c130f47-de59-4a68-bb35-fa85758b1ceb';
      } else if (cleanCode.contains('FALAH')) {
        derivedOrgName = "Ma'had Tahfidz Al-Falah";
        derivedPkg = 'lembaga_5';
        derivedOrgId = 'org_mahad_tahfidz_al_falah';
      } else {
        final parts = cleanCode.split('-');
        if (parts.length >= 2 && parts[1].length >= 3) {
          derivedOrgName = 'Lembaga ${parts[1]}';
          derivedOrgId = 'org_${parts[1].toLowerCase()}';
        }
      }

      await _saveLocalUserSession(
        orgId: derivedOrgId,
        orgName: derivedOrgName,
        orgType: derivedPkg.contains('personal') || derivedPkg.contains('trial') ? 'personal' : 'lembaga',
        packageType: derivedPkg,
        role: 'ustadz',
        displayName: displayName,
      );
      return {
        'success': true,
        'message': 'Aktivasi Guru Berhasil!',
        'role': 'ustadz',
        'org_id': derivedOrgId,
        'org_name': derivedOrgName,
        'package_type': derivedPkg,
      };
    } else {
      return {
        'success': false,
        'message': 'Kode Aktivasi Guru tidak valid atau tidak terdaftar.'
      };
    }
  }

  /// Aktivasi Santri (Validasi Kode Santri Tanpa Menyimpan Biodata ke DB)
  static Future<Map<String, dynamic>> registerStudent({
    required String studentCode,
    required String displayName,
  }) async {
    if (_isInitialized && _client != null) {
      try {
        final response = await _client!.rpc('register_student_rpc', params: {
          'p_student_code': studentCode.trim().toUpperCase(),
        });

        final result = response is String ? jsonDecode(response) : response;
        if (result['success'] == true) {
          await _saveLocalUserSession(
            orgId: result['org_id'] ?? '0c130f47-de59-4a68-bb35-fa85758b1ceb',
            orgName: result['org_name'] ?? 'Lembaga Wasl',
            orgType: result['org_type'] ?? 'lembaga',
            packageType: result['package_type'] ?? 'lembaga_5',
            role: 'santri',
            displayName: displayName,
          );
        }
        return Map<String, dynamic>.from(result);
      } catch (e) {
        debugPrint('[Wasl] register_student_rpc error: $e');
      }
    }

    // Mock Offline Mode (Deterministic Fallback matching Teacher)
    await Future.delayed(const Duration(milliseconds: 400));
    final cleanCode = studentCode.trim().toUpperCase();
    if (cleanCode.startsWith('SANTRI-') || cleanCode.length >= 6) {
      String derivedOrgName = 'Abu Salahuddin';
      String derivedPkg = 'personal';
      String derivedOrgId = '0c130f47-de59-4a68-bb35-fa85758b1ceb';

      if (cleanCode.contains('ADIMAS')) {
        derivedOrgName = 'Abu Salahuddin';
        derivedPkg = 'trial_3_days';
        derivedOrgId = '0c130f47-de59-4a68-bb35-fa85758b1ceb';
      } else if (cleanCode.contains('FALAH')) {
        derivedOrgName = "Ma'had Tahfidz Al-Falah";
        derivedPkg = 'lembaga_5';
        derivedOrgId = 'org_mahad_tahfidz_al_falah';
      } else {
        final parts = cleanCode.split('-');
        if (parts.length >= 2 && parts[1].length >= 3) {
          derivedOrgName = 'Lembaga ${parts[1]}';
          derivedOrgId = 'org_${parts[1].toLowerCase()}';
        }
      }

      await _saveLocalUserSession(
        orgId: derivedOrgId,
        orgName: derivedOrgName,
        orgType: derivedPkg.contains('personal') || derivedPkg.contains('trial') ? 'personal' : 'lembaga',
        packageType: derivedPkg,
        role: 'santri',
        displayName: displayName,
      );
      return {
        'success': true,
        'message': 'Aktivasi Santri Berhasil!',
        'role': 'santri',
        'org_id': derivedOrgId,
        'org_name': derivedOrgName,
        'package_type': derivedPkg,
      };
    } else {
      return {
        'success': false,
        'message': 'Kode Santri tidak valid atau tidak terdaftar.'
      };
    }
  }

  // ============================================================================
  // REAL-TIME TALAQQI SESSION & MUSHAF SYNCHRONIZATION (GURU & SANTRI 1-CODE BINDING)
  // ============================================================================
  static final Map<String, RealtimeChannel> _activeChannels = {};
  static final Map<String, StreamController<Map<String, dynamic>>> _sessionStreamControllers = {};
  static final Map<String, Map<String, dynamic>> _inMemorySessionCache = {};
  static final Map<String, DateTime> _lastSessionEndedAt = {};

  static void clearSessionCache(String orgId) {
    if (orgId.isNotEmpty) {
      _inMemorySessionCache.remove(orgId);
      _lastSessionEndedAt.remove(orgId);
    }
  }

  static StreamController<Map<String, dynamic>> _getEventController(String orgId) {
    if (!_sessionStreamControllers.containsKey(orgId) || _sessionStreamControllers[orgId]!.isClosed) {
      _sessionStreamControllers[orgId] = StreamController<Map<String, dynamic>>.broadcast();
    }
    return _sessionStreamControllers[orgId]!;
  }

  static void _emitRealtimeEvent(String orgId, String eventType, Map<String, dynamic> payload) {
    final eventMap = {
      '_event': eventType,
      ...payload,
    };
    if (eventType == 'session_update' || eventType == 'mushaf_sync') {
      _inMemorySessionCache[orgId] = {
        ...(_inMemorySessionCache[orgId] ?? {}),
        ...payload,
      };
    }
    _getEventController(orgId).add(eventMap);
  }

  static void _evaluatePresenceState(String orgId, RealtimeChannel ch) {
    try {
      final state = ch.presenceState();
      Map<String, dynamic>? ustadzPayload;
      final santriList = <Map<String, dynamic>>[];

      for (final singlePresence in state) {
        for (final presence in singlePresence.presences) {
          final payload = Map<String, dynamic>.from(presence.payload);
          final role = (payload['role'] ?? '').toString().toLowerCase();
          if (role == 'ustadz' || payload['is_live'] == true) {
            ustadzPayload = payload;
          } else if (role == 'santri') {
            santriList.add(payload);
          }
        }
      }

      final endedAt = _lastSessionEndedAt[orgId];
      if (endedAt != null) {
        final rawUpdated = ustadzPayload?['updated_at'] ?? ustadzPayload?['started_at'] ?? ustadzPayload?['joined_at'];
        DateTime? presenceTime;
        if (rawUpdated != null) {
          presenceTime = DateTime.tryParse(rawUpdated.toString())?.toUtc();
        }
        if (presenceTime != null && presenceTime.isAfter(endedAt)) {
          // Ustadz memulai sesi baru secara sah setelah sesi sebelumnya berakhir
          _lastSessionEndedAt.remove(orgId);
        } else if (DateTime.now().toUtc().difference(endedAt).inSeconds < 8) {
          return; // Sesi lama baru saja berakhir, abaikan sisa presence lama
        }
      }

      if (ustadzPayload != null) {
        final classType = (ustadzPayload['class_type'] ?? 'private').toString().toLowerCase();
        final isPrivate = classType != 'halaqoh' && classType != 'group';
        final sessionData = {
          'is_live': true,
          'teacher_name': ustadzPayload['teacher_name'] ?? 'Ustadz Pengampu',
          'class_type': classType,
          'halaqoh_title': ustadzPayload['halaqoh_title'] ?? (isPrivate ? 'Kelas Private' : 'Kelas Halaqoh'),
          'active_student_count': isPrivate ? (santriList.isNotEmpty ? 1 : 0) : santriList.length,
          'active_student_name': isPrivate && santriList.isNotEmpty ? (santriList.first['santri_name'] ?? 'Santri') : '',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        _inMemorySessionCache[orgId] = sessionData;
        _emitRealtimeEvent(orgId, 'session_update', sessionData);
      } else {
        // Tidak ada ustadz di presence channel
        final cached = _inMemorySessionCache[orgId];
        if (cached != null && cached['is_live'] == true) {
          final sessionData = {
            'is_live': false,
            'active_student_count': 0,
            'active_student_name': '',
            'class_type': cached['class_type'] ?? 'private',
            'halaqoh_title': cached['halaqoh_title'] ?? 'Kelas Private',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
          _inMemorySessionCache[orgId] = sessionData;
          _emitRealtimeEvent(orgId, 'session_update', sessionData);
        }
      }
    } catch (e) {
      debugPrint('[Wasl] _evaluatePresenceState error: $e');
    }
  }

  static Future<RealtimeChannel?> _ensureChannel(String orgId) async {
    if (orgId.isEmpty) return null;
    if (_activeChannels.containsKey(orgId)) {
      return _activeChannels[orgId]!;
    }
    if (!_isInitialized || _client == null) {
      return null;
    }

    try {
      final ch = _client!.channel(
        'halaqoh_$orgId',
        opts: const RealtimeChannelConfig(self: false),
      );
      _activeChannels[orgId] = ch;

      ch
        .onBroadcast(event: 'session_update', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          final isLive = data['is_live'] == true;
          if (!isLive) {
            _lastSessionEndedAt[orgId] = DateTime.now().toUtc();
            if (_inMemorySessionCache.containsKey(orgId)) {
              _inMemorySessionCache[orgId]!['is_live'] = false;
              _inMemorySessionCache[orgId]!['active_student_count'] = 0;
              _inMemorySessionCache[orgId]!['active_student_name'] = '';
            }
          } else {
            _lastSessionEndedAt.remove(orgId);
          }
          _emitRealtimeEvent(orgId, 'session_update', data);
        })
        .onBroadcast(event: 'mushaf_sync', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          _emitRealtimeEvent(orgId, 'mushaf_sync', data);
        })
        .onBroadcast(event: 'student_interaction', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          _emitRealtimeEvent(orgId, 'student_interaction', data);
        })
        .onBroadcast(event: 'talaqqi_annotation', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          _emitRealtimeEvent(orgId, 'talaqqi_annotation', data);
        })
        .onBroadcast(event: 'whiteboard_sync', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          _emitRealtimeEvent(orgId, 'whiteboard_sync', data);
        })
        .onBroadcast(event: 'screenshare_sync', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          _emitRealtimeEvent(orgId, 'screenshare_sync', data);
        })
        .onBroadcast(event: 'mushaf_scroll', callback: (payload) {
          final data = Map<String, dynamic>.from(payload);
          _emitRealtimeEvent(orgId, 'mushaf_scroll', data);
        })
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'talaqqi_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'org_id',
            value: orgId,
          ),
          callback: (payload) {
            final newRecord = payload.newRecord;
            if (newRecord.isNotEmpty) {
              final data = Map<String, dynamic>.from(newRecord);
              final isLive = data['is_live'] == true;
              if (!isLive) {
                _lastSessionEndedAt[orgId] = DateTime.now().toUtc();
              } else {
                final endedAt = _lastSessionEndedAt[orgId];
                if (endedAt != null) {
                  final rawUpdated = data['updated_at'];
                  DateTime? dbTime;
                  if (rawUpdated != null) {
                    dbTime = DateTime.tryParse(rawUpdated.toString())?.toUtc();
                  }
                  if (dbTime != null && dbTime.isAfter(endedAt)) {
                    _lastSessionEndedAt.remove(orgId);
                  } else if (DateTime.now().toUtc().difference(endedAt).inSeconds < 10) {
                    // Sesi lama baru selesai, abaikan echo lama dari database
                    return;
                  }
                }
                _lastSessionEndedAt.remove(orgId);
              }
              _emitRealtimeEvent(orgId, 'session_update', data);
            }
          },
        )
        .onPresenceSync((_) {
          _evaluatePresenceState(orgId, ch);
        })
        .onPresenceJoin((_) {
          _evaluatePresenceState(orgId, ch);
        })
        .onPresenceLeave((_) {
          _evaluatePresenceState(orgId, ch);
        });

      final completer = Completer<void>();
      ch.subscribe((status, [error]) {
        debugPrint('[Wasl] Channel halaqoh_$orgId status: $status, error: $error');
        if (status == RealtimeSubscribeStatus.subscribed ||
            status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          if (!completer.isCompleted) completer.complete();
        }
      });

      try {
        await completer.future.timeout(const Duration(milliseconds: 2500));
      } catch (_) {}

      return ch;
    } catch (e) {
      debugPrint('[Wasl] Error initializing realtime channel: $e');
      return null;
    }
  }

  /// Guru mengaktifkan atau menonaktifkan status Live kelas Halaqoh / Privat
  static Future<void> setTalaqqiSessionState({
    required String orgId,
    required String teacherName,
    required String roomName,
    required bool isLive,
    String classType = 'private',
    String? halaqohTitle,
    int surahNumber = 1,
    String surahName = 'Al-Fatihah',
    bool isMushafOpen = false,
    bool isWhiteboard = false,
    String? canvasMode,
    double? fontMultiplier,
    bool? teacherMicOn,
    bool? teacherCameraOn,
    int? activeStudentCount,
    String? activeStudentName,
    String? activePdfUrl,
    String? activePdfName,
    String? activePdfId,
    String? spotlightedStudentId,
    String? spotlightedStudentName,
  }) async {
    final payload = {
      'org_id': orgId,
      'room_name': roomName,
      'teacher_name': teacherName,
      'is_live': isLive,
      'class_type': classType,
      'halaqoh_title': halaqohTitle ?? (classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private'),
      'current_surah_number': surahNumber,
      'current_surah_name': surahName,
      'is_mushaf_open': isMushafOpen,
      'is_whiteboard': isWhiteboard,
      if (canvasMode != null) 'canvas_mode': canvasMode,
      if (activePdfUrl != null) 'active_pdf_url': activePdfUrl,
      if (activePdfName != null) 'active_pdf_name': activePdfName,
      if (activePdfId != null) 'active_pdf_id': activePdfId,
      if (fontMultiplier != null) 'font_multiplier': fontMultiplier,
      if (teacherMicOn != null) 'teacher_mic_on': teacherMicOn,
      if (teacherCameraOn != null) 'teacher_camera_on': teacherCameraOn,
      if (!isLive) 'active_student_count': 0 else if (activeStudentCount != null) 'active_student_count': activeStudentCount,
      if (!isLive) 'active_student_name': '' else if (activeStudentName != null) 'active_student_name': activeStudentName,
      if (spotlightedStudentId != null) 'spotlighted_student_id': spotlightedStudentId,
      if (spotlightedStudentName != null) 'spotlighted_student_name': spotlightedStudentName,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (!isLive) {
      _lastSessionEndedAt[orgId] = DateTime.now().toUtc();
    } else {
      _lastSessionEndedAt.remove(orgId);
    }

    _inMemorySessionCache[orgId] = payload;
    _emitRealtimeEvent(orgId, 'session_update', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      // 1. Broadcast via Supabase Realtime WebSocket SECARA INSTAN (<20ms)
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          try {
            if (isLive) {
              await channel.track(payload);
            } else {
              await channel.untrack();
            }
          } catch (_) {}
          await channel.sendBroadcastMessage(
            event: 'session_update',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Supabase Broadcast/Track Error: $e');
      }

      // 2. Simpan secara persisten ke tabel database talaqqi_sessions
      final dbPayload = {
        'org_id': orgId,
        'teacher_name': teacherName,
        'room_name': roomName,
        'is_live': isLive,
        'class_type': classType,
        'halaqoh_title': halaqohTitle ?? (classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private'),
        'current_surah_number': surahNumber,
        'current_surah_name': surahName,
        'is_mushaf_open': isMushafOpen,
        'is_whiteboard': isWhiteboard,
        'canvas_mode': canvasMode ?? 'mushaf',
        'active_pdf_url': canvasMode == 'pdf' ? activePdfUrl : null,
        'active_pdf_name': canvasMode == 'pdf' ? activePdfName : null,
        'active_pdf_id': canvasMode == 'pdf' ? activePdfId : null,
        if (fontMultiplier != null) 'font_multiplier': fontMultiplier,
        if (teacherMicOn != null) 'teacher_mic_on': teacherMicOn,
        if (teacherCameraOn != null) 'teacher_camera_on': teacherCameraOn,
        'active_student_count': isLive ? (activeStudentCount ?? 0) : 0,
        'active_student_name': isLive ? (activeStudentName ?? '') : '',
        if (spotlightedStudentId != null) 'spotlighted_student_id': spotlightedStudentId,
        if (spotlightedStudentName != null) 'spotlighted_student_name': spotlightedStudentName,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      if (!isLive) {
        // Saat sesi diakhiri, tunggu write database selesai agar status mati seketika dan konsisten
        try {
          await _client!.from('talaqqi_sessions').upsert(dbPayload).timeout(const Duration(seconds: 2));
        } catch (e) {
          debugPrint('[Wasl] End-session DB sync warning: $e');
        }
      } else {
        unawaited(() async {
          try {
            await _client!.from('talaqqi_sessions').upsert(dbPayload);
          } catch (e) {
            debugPrint('[Wasl] Supabase talaqqi_sessions DB upsert warning: $e');
          }
        }());
      }
    }
  }

  /// Santri atau Guru mengupdate status keterisian ruang kelas private (1-on-1 gating)
  static Future<void> updateSessionOccupied({
    required String orgId,
    required bool isOccupied,
    required String studentName,
  }) async {
    final currentLive = _inMemorySessionCache[orgId]?['is_live'] ?? true;
    final payload = {
      'is_live': currentLive,
      'active_student_count': isOccupied ? 1 : 0,
      'active_student_name': isOccupied ? studentName : '',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (_inMemorySessionCache.containsKey(orgId)) {
      _inMemorySessionCache[orgId]!['active_student_count'] = isOccupied ? 1 : 0;
      _inMemorySessionCache[orgId]!['active_student_name'] = isOccupied ? studentName : '';
    }

    _emitRealtimeEvent(orgId, 'session_occupied', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      // 1. WebSocket Broadcast Instan
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'session_update',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] updateSessionOccupied broadcast error: $e');
      }

      // 2. Update Database talaqqi_sessions
      unawaited(() async {
        try {
          await _client!.from('talaqqi_sessions').update({
            'active_student_count': isOccupied ? 1 : 0,
            'active_student_name': isOccupied ? studentName : '',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('org_id', orgId);
        } catch (e) {
          debugPrint('[Wasl] updateSessionOccupied DB error: $e');
        }
      }());
    }
  }

  /// Daftarkan kehadiran Guru di Presence WebSocket channel
  static Future<void> trackTeacherPresence({
    required String orgId,
    required String teacherName,
    required String classType,
    String? halaqohTitle,
  }) async {
    if (orgId.isEmpty) return;
    try {
      final ch = await _ensureChannel(orgId);
      if (ch != null) {
        final nowUtc = DateTime.now().toUtc().toIso8601String();
        await ch.track({
          'role': 'ustadz',
          'teacher_name': teacherName,
          'class_type': classType,
          'halaqoh_title': halaqohTitle ?? (classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private'),
          'is_live': true,
          'joined_at': nowUtc,
          'started_at': nowUtc,
          'updated_at': nowUtc,
        });
      }
    } catch (e) {
      debugPrint('[Wasl] trackTeacherPresence error: $e');
    }
  }

  /// Hapus kehadiran Guru dari Presence WebSocket channel
  static Future<void> untrackTeacherPresence(String orgId) async {
    if (orgId.isEmpty) return;
    try {
      final ch = _activeChannels[orgId];
      if (ch != null) {
        await ch.untrack();
      }
    } catch (_) {}
  }

  /// Daftarkan kehadiran Santri di Presence WebSocket channel saat masuk ruang kelas
  static Future<void> trackStudentPresence({
    required String orgId,
    required String studentName,
    String classType = 'private',
  }) async {
    if (orgId.isEmpty) return;
    try {
      final ch = await _ensureChannel(orgId);
      if (ch != null) {
        await ch.track({
          'role': 'santri',
          'santri_name': studentName,
          'class_type': classType,
          'joined_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } catch (e) {
      debugPrint('[Wasl] trackStudentPresence error: $e');
    }
  }

  /// Hapus kehadiran Santri dari Presence WebSocket channel saat keluar ruang kelas
  static Future<void> untrackStudentPresence(String orgId) async {
    if (orgId.isEmpty) return;
    try {
      final ch = _activeChannels[orgId];
      if (ch != null) {
        await ch.untrack();
      }
    } catch (_) {}
  }

  /// Guru mengupdate status spotlight santri aktif di kelas halaqoh
  static Future<void> updateSessionSpotlight({
    required String orgId,
    required String? spotlightedStudentId,
    required String? spotlightedStudentName,
  }) async {
    final payload = {
      'spotlighted_student_id': spotlightedStudentId,
      'spotlighted_student_name': spotlightedStudentName,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    _emitRealtimeEvent(orgId, 'session_spotlight', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        await _client!.from('talaqqi_sessions').update({
          'spotlighted_student_id': spotlightedStudentId,
          'spotlighted_student_name': spotlightedStudentName,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('org_id', orgId);
      } catch (e) {
        debugPrint('[Wasl] updateSessionSpotlight DB error: $e');
      }

      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'session_update',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] updateSessionSpotlight broadcast error: $e');
      }
    }
  }

  /// Guru mensinkronkan Mushaf ke Santri saat surah / mushaf dibuka
  static Future<void> syncMushafState({
    required String orgId,
    required int surahNumber,
    required String surahName,
    required bool isMushafOpen,
    double? fontMultiplier,
  }) async {
    final payload = {
      'current_surah_number': surahNumber,
      'current_surah_name': surahName,
      'is_mushaf_open': isMushafOpen,
      if (fontMultiplier != null) 'font_multiplier': fontMultiplier,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    _emitRealtimeEvent(orgId, 'mushaf_sync', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'mushaf_sync',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Supabase Mushaf Sync Error: $e');
      }
    }
  }

  /// Sinkronisasi Scroll Mushaf (Guru ke Murid)
  static Future<void> syncMushafScroll({
    required String orgId,
    required double scrollPercent,
    double? scrollOffset,
    int? topAyahIndex,
    double? fractionInAyah,
    int? surahNumber,
  }) async {
    final payload = {
      'scroll_percent': scrollPercent,
      if (scrollOffset != null) 'scroll_offset': scrollOffset,
      if (topAyahIndex != null) 'top_ayah_index': topAyahIndex,
      if (fractionInAyah != null) 'fraction_in_ayah': fractionInAyah,
      if (surahNumber != null) 'surah_number': surahNumber,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    _emitRealtimeEvent(orgId, 'mushaf_scroll', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'mushaf_scroll',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Supabase Mushaf Scroll Sync Error: $e');
      }
    }
  }

  /// Sinkronisasi Anotasi / Coretan / Stabilo / Penghapus / Clear All ke seluruh peserta
  static Future<void> syncTalaqqiAnnotation({
    required String orgId,
    required String action, // 'add_stroke', 'erase_stroke', 'clear_all', 'full_sync'
    Map<String, dynamic>? strokeData,
    String? erasedStrokeId,
    List<Map<String, dynamic>>? allStrokes,
  }) async {
    final payload = {
      'annotation_action': action,
      if (strokeData != null) 'stroke': strokeData,
      if (erasedStrokeId != null) 'erased_id': erasedStrokeId,
      if (allStrokes != null) 'all_strokes': allStrokes,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    _emitRealtimeEvent(orgId, 'talaqqi_annotation', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'talaqqi_annotation',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Supabase Annotation Sync Error: $e');
      }
    }
  }

  /// Sinkronisasi Mode Kanvas (Mushaf vs Papan Tulis / Whiteboard)
  static Future<void> syncWhiteboardState({
    required String orgId,
    required bool isWhiteboard,
    String? theme,
  }) async {
    final payload = {
      'is_whiteboard': isWhiteboard,
      'whiteboard_theme': theme ?? 'dark_chalk',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    _emitRealtimeEvent(orgId, 'whiteboard_sync', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'whiteboard_sync',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Supabase Whiteboard Sync Error: $e');
      }
    }
  }

  /// Sinkronisasi Dokumen / Kitab PDF Interaktif Real-time
  static Future<void> syncPdfState({
    required String orgId,
    required Map<String, dynamic> pdfState,
  }) async {
    final payload = {
      '_event': 'pdf_sync',
      ...pdfState,
      'canvas_mode': 'pdf',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    _emitRealtimeEvent(orgId, 'pdf_sync', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'pdf_sync',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Supabase PDF Sync Error: $e');
      }
    }
  }

  /// Santri mengirim interaksi ke Ustadz (Angkat Tangan / Info Santri)
  static Future<void> sendStudentInteraction({
    required String orgId,
    required String santriName,
    required bool handRaised,
    bool? micOn,
    bool? cameraOn,
    bool isJoin = false,
  }) async {
    final payload = {
      'action': isJoin ? 'join' : 'heartbeat',
      'santri_name': santriName,
      'hand_raised': handRaised,
      'student_mic_on': micOn ?? false,
      'student_camera_on': cameraOn ?? false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    _emitRealtimeEvent(orgId, 'student_interaction', payload);

    if (_isInitialized && _client != null && orgId.isNotEmpty) {
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          await channel.sendBroadcastMessage(
            event: 'student_interaction',
            payload: payload,
          );
        }
      } catch (e) {
        debugPrint('[Wasl] Student interaction broadcast error: $e');
      }
    }
  }

  /// Ambil status sesi terkini dari Database Supabase (dengan fallback Realtime & Cache)
  static Future<Map<String, dynamic>?> fetchActiveSession(String orgId) async {
    if (orgId.isEmpty) return null;

    if (_isInitialized && _client != null) {
      // 1. Prioritas Utama: Query langsung dari tabel database talaqqi_sessions
      try {
        final data = await _client!
            .from('talaqqi_sessions')
            .select()
            .eq('org_id', orgId)
            .maybeSingle();

        if (data != null && data.isNotEmpty) {
          final sessionMap = Map<String, dynamic>.from(data);
          
          // Hanya tangkal jika sesi baru saja diakhiri secara manual oleh pengguna lokal dalam 10 detik terakhir
          // KECUALI jika waktu updated_at di database adalah setelah waktu berakhirnya sesi (sesi baru)
          final endedAt = _lastSessionEndedAt[orgId];
          if (endedAt != null && sessionMap['is_live'] == true) {
            final rawUpdated = sessionMap['updated_at'];
            DateTime? lastUpdated;
            if (rawUpdated != null) {
              lastUpdated = DateTime.tryParse(rawUpdated.toString())?.toUtc();
            }
            if (lastUpdated != null && lastUpdated.isAfter(endedAt)) {
              // Sesi baru yang sah dari Ustadz
              _lastSessionEndedAt.remove(orgId);
            } else if (DateTime.now().toUtc().difference(endedAt).inSeconds < 10) {
              sessionMap['is_live'] = false;
              sessionMap['active_student_count'] = 0;
              sessionMap['active_student_name'] = '';
            }
          }

          // Periksa waktu updated_at: jika lebih dari 120 detik tidak ada heartbeat saat is_live true,
          // anggap sesi telah selesai agar tidak nyangkut (toleransi koneksi & clock skew)
          if (sessionMap['is_live'] == true && sessionMap['updated_at'] != null) {
            try {
              final rawStr = sessionMap['updated_at'].toString().trim();
              DateTime? lastUpdated;
              if (rawStr.endsWith('Z') || rawStr.contains('+') || RegExp(r'-\d\d:\d\d').hasMatch(rawStr)) {
                lastUpdated = DateTime.tryParse(rawStr)?.toUtc();
              } else {
                final parsed = DateTime.tryParse(rawStr);
                if (parsed != null) {
                  lastUpdated = DateTime.utc(
                    parsed.year,
                    parsed.month,
                    parsed.day,
                    parsed.hour,
                    parsed.minute,
                    parsed.second,
                    parsed.millisecond,
                    parsed.microsecond,
                  );
                }
              }
              if (lastUpdated != null) {
                final nowUtc = DateTime.now().toUtc();
                final diffSeconds = nowUtc.difference(lastUpdated).inSeconds;
                // Hanya matikan jika benar-benar mati lebih dari 120 detik
                if (diffSeconds > 120) {
                  sessionMap['is_live'] = false;
                  sessionMap['active_student_count'] = 0;
                  sessionMap['active_student_name'] = '';
                }
              }
            } catch (_) {}
          }

          _inMemorySessionCache[orgId] = sessionMap;
          return sessionMap;
        } else {
          final emptySession = <String, dynamic>{
            'is_live': false,
            'active_student_count': 0,
            'active_student_name': '',
            'class_type': 'private',
            'halaqoh_title': 'Kelas Private',
          };
          _inMemorySessionCache[orgId] = emptySession;
          return emptySession;
        }
      } catch (e) {
        debugPrint('[Wasl] fetchActiveSession DB query error/fallback: $e');
      }

      // 2. Fallback: Presence State di Realtime Channel
      try {
        final channel = await _ensureChannel(orgId);
        if (channel != null) {
          final state = channel.presenceState();
          for (final p in state) {
            for (final presence in p.presences) {
              final map = Map<String, dynamic>.from(presence.payload);
              if (map['is_live'] == true) {
                _inMemorySessionCache[orgId] = map;
                return map;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[Wasl] fetchActiveSession presence error: $e');
      }
    }

    if (_inMemorySessionCache.containsKey(orgId)) {
      return _inMemorySessionCache[orgId];
    }
    return null;
  }

  /// Berlangganan (Realtime Broadcast & Presence) perubahan sesi talaqqi & mushaf untuk Santri & Guru
  static StreamSubscription<Map<String, dynamic>>? subscribeToTalaqqiSession({
    required String orgId,
    required void Function(Map<String, dynamic> data) onSessionUpdate,
    void Function(Map<String, dynamic> data)? onMushafSync,
    void Function(Map<String, dynamic> data)? onStudentInteraction,
    void Function(Map<String, dynamic> data)? onAnnotationSync,
    void Function(Map<String, dynamic> data)? onWhiteboardSync,
    void Function(Map<String, dynamic> data)? onMushafScrollSync,
    void Function(Map<String, dynamic> data)? onPdfSync,
  }) {
    if (orgId.isEmpty) return null;

    _ensureChannel(orgId).then((ch) {
      if (ch != null) {
        _evaluatePresenceState(orgId, ch);
      }
    });

    return _getEventController(orgId).stream.listen((eventMap) {
      final eventType = eventMap['_event'] as String?;
      final data = Map<String, dynamic>.from(eventMap)..remove('_event');

      if (eventType != null) {
        switch (eventType) {
          case 'session_update':
            onSessionUpdate(data);
            break;
          case 'mushaf_sync':
            onMushafSync?.call(data);
            break;
          case 'student_interaction':
            onStudentInteraction?.call(data);
            break;
          case 'talaqqi_annotation':
            onAnnotationSync?.call(data);
            break;
          case 'whiteboard_sync':
            onWhiteboardSync?.call(data);
            break;
          case 'pdf_sync':
            onPdfSync?.call(data);
            break;
          case 'mushaf_scroll':
            onMushafScrollSync?.call(data);
            break;
          default:
            onSessionUpdate(data);
            break;
        }
        return;
      }

      // Fallback for events without explicit _event tag
      if (data.containsKey('canvas_mode') && data['canvas_mode'] == 'pdf') {
        onPdfSync?.call(data);
      } else if (data.containsKey('is_live')) {
        onSessionUpdate(data);
      } else if (data.containsKey('is_whiteboard')) {
        onWhiteboardSync?.call(data);
      } else if (data.containsKey('current_surah_number') || data.containsKey('is_mushaf_open')) {
        onMushafSync?.call(data);
      }
    });
  }

  // ============================================================================
  // LOCAL HP SESSION STORAGE ONLY (TIDAK KE CLOUD)
  // ============================================================================
  static Future<void> _saveLocalUserSession({
    required String orgId,
    required String orgName,
    required String orgType,
    required String packageType,
    required String role,
    required String displayName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wasl_org_id', orgId);
    await prefs.setString('wasl_org_name', orgName);
    await prefs.setString('wasl_org_type', orgType);
    await prefs.setString('wasl_package_type', packageType);
    await prefs.setString('wasl_user_role', role);
    await prefs.setString('wasl_display_name', displayName);
  }

  static Future<Map<String, String?>> getLocalUserSession() async {
    final prefs = await SharedPreferences.getInstance();
    String? orgId = prefs.getString('wasl_org_id');
    final orgName = prefs.getString('wasl_org_name');
    
    // Auto-migrate legacy mock-org random timestamps to deterministic ID
    if (orgId == null || orgId.isEmpty || orgId.startsWith('mock-org-')) {
      if (orgName != null && orgName.isNotEmpty) {
        if (orgName.contains('Salahuddin') || orgName.contains('Adimas')) {
          orgId = '0c130f47-de59-4a68-bb35-fa85758b1ceb';
        } else if (orgName.contains('Falah')) {
          orgId = 'org_mahad_tahfidz_al_falah';
        } else {
          orgId = 'org_${orgName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
        }
        await prefs.setString('wasl_org_id', orgId);
      } else {
        orgId = '0c130f47-de59-4a68-bb35-fa85758b1ceb';
      }
    }

    return {
      'orgId': orgId,
      'orgName': orgName,
      'orgType': prefs.getString('wasl_org_type'),
      'packageType': prefs.getString('wasl_package_type'),
      'role': prefs.getString('wasl_user_role'),
      'displayName': prefs.getString('wasl_display_name'),
    };
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('wasl_org_id');
    await prefs.remove('wasl_org_name');
    await prefs.remove('wasl_org_type');
    await prefs.remove('wasl_package_type');
    await prefs.remove('wasl_user_role');
    await prefs.remove('wasl_display_name');
  }

  /// Ambil detail terbaru lembaga dari database Supabase (jika terhubung)
  static Future<Map<String, dynamic>> fetchOrganizationDetails() async {
    final local = await getLocalUserSession();
    final orgId = local['orgId'];

    if (_isInitialized && _client != null && orgId != null && orgId.isNotEmpty) {
      try {
        final data = await _client!
            .from('organizations')
            .select('*')
            .eq('id', orgId)
            .maybeSingle();
        if (data != null) {
          final prefs = await SharedPreferences.getInstance();
          if (data['name'] != null) await prefs.setString('wasl_org_name', data['name']);
          if (data['package_type'] != null) await prefs.setString('wasl_package_type', data['package_type']);
          return Map<String, dynamic>.from(data);
        }
      } catch (e) {
        debugPrint('[Wasl] Error fetch org: $e');
      }
    }

    return {
      'id': orgId ?? 'org-default',
      'name': local['orgName'] ?? "Ma'had Tahfidz Al-Falah",
      'package_type': local['packageType'] ?? 'lembaga_5',
      'org_type': local['orgType'] ?? 'lembaga',
      'is_active': true,
    };
  }
}
