part of 'halaqoh_talaqqi_screen.dart';

extension _HalaqohTalaqqiScreenLivekitExt on _HalaqohTalaqqiScreenState {

  void _broadcastLivekitData(Map<String, dynamic> payload, {bool reliable = true}) {
    if (_livekitRoom != null && _livekitRoom!.localParticipant != null) {
      try {
        final bytes = utf8.encode(jsonEncode(payload));
        _livekitRoom!.localParticipant!.publishData(bytes, reliable: reliable);
      } catch (e) {
        debugPrint('[Wasl LiveKit Data] Send Error: $e');
      }
    }
  }

  void _handleIncomingLivekitData(Map<String, dynamic> data, {Participant? sender}) async {
    if (!mounted) return;
    final eventType = data['_event'] as String?;

    if (eventType != null) {
      // Validasi otoritas pengirim: Hanya Ustadz yang berhak mengirim event kontrol sesi
      final isSenderGuru = sender == null || sender.identity.toLowerCase().startsWith('guru');
      const teacherOnlyEvents = {
        'session_ended',
        'session_update',
        'teacher_away',
        'teacher_rejoined',
        'mute_all_command',
        'halaqoh_mute_all',
        'mushaf_sync',
        'pdf_sync',
        'pdf_close',
        'halaqoh_spotlight',
        'talaqqi_annotation',
        'laser_pointer',
        'mushaf_scroll',
        'whiteboard_sync',
        'screenshare_sync',
      };

      if (!isSenderGuru && teacherOnlyEvents.contains(eventType)) {
        debugPrint('[Wasl Security] Mengabaikan event "$eventType" karena pengirim bukan Ustadz (${sender.identity})');
        return;
      }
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
            final spotId = (data['spotlighted_student_id'] as String?)?.trim();
            final spotName = (data['spotlighted_student_name'] as String?)?.trim();
            final myKey = _normalizeParticipantKey(widget.santriName);
            final isTargetMe = (spotId != null && spotId.isNotEmpty && _normalizeParticipantKey(spotId) == myKey) ||
                (spotName != null && spotName.isNotEmpty && _normalizeParticipantKey(spotName) == myKey);

            setState(() {
              _isRemoteGuruLive = true;
              _isTeacherTemporaryAway = false;
              _isTeacherReconnecting = false;
              _reconnectTimer?.cancel();
              _teacherDisconnectedSeconds = 0;
              final tName = data['teacher_name'] as String?;
              if (tName != null && tName.isNotEmpty) {
                _remoteGuruName = tName;
              }
              if (spotId != null || spotName != null) {
                _spotlightedStudentId = (spotId != null && spotId.isNotEmpty) ? spotId : null;
                _spotlightedStudentName = (spotName != null && spotName.isNotEmpty) ? spotName : null;
                _isSpotlightedByTeacher = isTargetMe;
              }
            });

            // Santri merespons status lokalnya agar roster & status Ustadz terisi lengkap seketika
            _broadcastLivekitData({
              '_event': 'student_interaction',
              'action': 'state_sync',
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

        // ─────────────────────────────────────────────────────────────────
        // Perintah Bisukan/Izinkan Semua dari Ustadz
        // Server sudah enforce di level SFU, event ini hanya untuk update UI santri
        // ─────────────────────────────────────────────────────────────────
        case 'mute_all_command':
          if (!widget.isGuru) {
            final shouldBeMuted = data['muted'] == true;
            final teacherName = (data['teacher_name'] as String?) ?? 'Ustadz';

            setState(() {
              _isAllMuted = shouldBeMuted;
              _isMicOn = !shouldBeMuted;
            });

            if (_livekitRoom != null && _livekitRoom!.localParticipant != null) {
              try {
                await _livekitRoom!.localParticipant!.setMicrophoneEnabled(!shouldBeMuted);
                final audioPubs = _livekitRoom!.localParticipant!.audioTrackPublications;
                for (final pub in audioPubs) {
                  if (shouldBeMuted) {
                    await pub.mute();
                  } else {
                    await pub.unmute();
                  }
                }
              } catch (e) {
                debugPrint('[Wasl LiveKit] setMicrophoneEnabled error: $e');
              }
            }

            SupabaseService.sendStudentInteraction(
              orgId: _effectiveOrgId,
              santriName: widget.santriName,
              handRaised: _isHandRaised,
              micOn: !shouldBeMuted,
              cameraOn: _isCameraOn,
            );

            // Tampilkan notifikasi ke santri
            if (mounted) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      Icon(
                        shouldBeMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          shouldBeMuted
                              ? '$teacherName membisukan mic. Silakan dengarkan.'
                              : '$teacherName mengizinkan Anda berbicara kembali. Mikrofon aktif.',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: shouldBeMuted
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF0D9488),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  duration: const Duration(seconds: 4),
                ),
              );
            }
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
          final rawId = (data['student_id'] ?? data['santri_name'] ?? 'santri').toString();
          final rawName = (data['santri_name'] ?? 'Santri').toString();
          // Validasi identitas asli dari LiveKit token jika ada sender terverifikasi
          final sId = (sender != null && sender.identity.isNotEmpty) ? sender.identity : rawId;
          final sName = (sender != null && sender.name.isNotEmpty) ? sender.name : rawName;
          final action = data['action'] as String?;
          final isJoin = action == 'join' || action == 'state_sync';
          final isLeave = action == 'leave';
          final sJoinedAt = data['joined_at'] != null
              ? (DateTime.tryParse(data['joined_at'].toString()) ?? DateTime.now())
              : DateTime.now();

          if (widget.isGuru) {
            if (isLeave) {
              _applyHalaqohStudentLeave(rawId: sId, name: sName);
              break;
            }

            if (!isJoin && data['action'] == 'heartbeat' && !_rosterHasParticipant(rawId: sId, name: sName)) {
              break;
            }

            final isThisSpotlight = _isSpotlightedParticipant(sId, sName);
            if (isThisSpotlight) {
              _cancelSpotlightReconnectGracePeriod();
            }

            setState(() {
              _upsertHalaqohParticipant(
                rawId: sId,
                name: sName,
                joinedAt: sJoinedAt,
                isHandRaised: data.containsKey('hand_raised') ? data['hand_raised'] == true : null,
                isMicOn: data.containsKey('student_mic_on') ? data['student_mic_on'] == true : null,
                isCameraOn: data.containsKey('student_camera_on') ? data['student_camera_on'] == true : null,
                isSpotlighted: isThisSpotlight,
                isOnline: true,
              );

              // Update primary remote santri name & flags if in private mode or if spotlighted
              if (widget.classType == 'private' || isThisSpotlight || _spotlightedStudentId == null) {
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
              final strokesToSync = _drawingStrokes.length > 40
                  ? _drawingStrokes.sublist(_drawingStrokes.length - 40)
                  : _drawingStrokes;
              _broadcastLivekitData({
                '_event': 'talaqqi_annotation',
                'annotation_action': 'full_sync',
                'all_strokes': strokesToSync.map((s) => s.toJson()).toList(),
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
          final myLocalId = _normalizeParticipantKey(_livekitRoom?.localParticipant?.identity ?? '');

          final isTargetMe = (targetCleanKey.isNotEmpty && (targetCleanKey == myKey || targetCleanKey == myLocalId)) ||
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
            setState(() {
              _isAllMuted = true;
              _isMicOn = false;
            });
            if (_livekitRoom != null) {
              _livekitRoom!.localParticipant?.setMicrophoneEnabled(false);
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
            if (laser.isActive) {
              _activeLaserData = laser;
              _canvasUpdateNotifier.value++;
            } else {
              _laserFadeTimer = Timer(const Duration(milliseconds: 600), () {
                if (mounted) {
                  _activeLaserData = null;
                  _canvasUpdateNotifier.value++;
                }
              });
            }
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
              if (_isSpotlightedParticipant(sId, sName)) {
                _cancelSpotlightReconnectGracePeriod();
                _isRemoteSantriOnline = true;
                if (_isRemoteSantriCameraOn != camOn) {
                  _isRemoteSantriCameraOn = camOn;
                  needsRebuild = true;
                }
                if (camOn && widget.isGuru && _remoteVideoTrack == null && _livekitRoom != null) {
                  for (final p in _livekitRoom!.remoteParticipants.values) {
                    if (_isSpotlightedParticipant(p.identity, p.name)) {
                      for (final pub in p.videoTrackPublications) {
                        if (pub.track is VideoTrack) {
                          _remoteVideoTrack = pub.track as VideoTrack;
                          needsRebuild = true;
                          break;
                        }
                      }
                    }
                  }
                }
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

      if (!widget.isGuru && widget.classType != 'private') {
        final occupancy = await SupabaseService.fetchActiveSession(effectiveOrgId);
        final dbCount = (occupancy?['active_student_count'] as num?)?.toInt() ?? 0;
        if (dbCount >= _kHalaqohMaxSantri) {
          if (mounted) {
            _showHalaqohRoomFullDialog(dbCount);
          }
          return;
        }
      }

      late Room room;
      try {
        debugPrint('[Wasl Edge Function] Meminta token dari talaqqi_orchestrator...');
        final response = await SupabaseService.invokeTalaqqiOrchestrator(
          action: widget.isGuru ? 'start_class' : 'join_class',
          orgId: effectiveOrgId,
          guruName: widget.guruName,
          santriName: !widget.isGuru ? widget.santriName : null,
          classType: widget.classType,
          halaqohTitle: widget.halaqohTitle,
        );
        
        final token = response['token'];
        final livekitUrl = response['livekitUrl'];
        _effectiveRoomName = response['roomName'];

        // Pulihkan santri spotlight dari data session orchestrator jika Ustadz re-entry
        final sess = response['session'];
        if (widget.isGuru && sess is Map<String, dynamic>) {
          final spotId = sess['spotlighted_student_id'] as String?;
          final spotName = sess['spotlighted_student_name'] as String?;
          if (spotId != null && spotId.trim().isNotEmpty) {
            _spotlightedStudentId = spotId.trim();
            _spotlightedStudentName = (spotName != null && spotName.trim().isNotEmpty) ? spotName.trim() : null;
            _isRemoteSantriOnline = true;
            if (_spotlightedStudentName != null && _spotlightedStudentName!.isNotEmpty) {
              _remoteSantriName = _spotlightedStudentName!;
            }
          }
        }
        
        debugPrint('[Wasl LiveKit] Token didapat. Mencoba koneksi ke server: $livekitUrl');
        room = await LivekitService.connectToRoom(
          livekitUrl: livekitUrl,
          token: token,
        ).timeout(const Duration(seconds: 8));
        
        debugPrint('[Wasl LiveKit] Sukses terkoneksi!');
      } catch (e) {
        debugPrint('[Wasl Edge Function] Gagal konek: $e');
        if (mounted) {
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (dialogCtx) => AlertDialog(
              backgroundColor: const Color(0xFF0F172A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: AppColors.brandGold.withValues(alpha: 0.3)),
              ),
              title: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.amber, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Gagal Terhubung ke Kelas',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                e.toString().replaceAll('Exception: ', ''),
                style: GoogleFonts.plusJakartaSans(color: Colors.white70, fontSize: 13),
              ),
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
                      style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return;
      }


      if (!mounted) {
        await room.disconnect();
        await room.dispose();
        return;
      }

      final identity = widget.isGuru
          ? 'guru_${widget.guruName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}'
          : 'santri_${widget.santriName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';


      if (!widget.isGuru) {
        final otherSantriCount = room.remoteParticipants.values
            .where((p) => p.identity.startsWith('santri') && p.identity != identity)
            .length;
        if (otherSantriCount >= _kHalaqohMaxSantri) {
          debugPrint('[Wasl Halaqoh] Room penuh ($otherSantriCount santri). Menolak santri ke-${otherSantriCount + 1}.');
          await room.disconnect();
          await room.dispose();
          if (mounted) {
            _showHalaqohRoomFullDialog(otherSantriCount);
          }
          return;
        }
        unawaited(
          SupabaseService.trackStudentPresence(
            orgId: effectiveOrgId,
            studentName: widget.santriName,
            classType: 'halaqoh',
          ),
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
                final strokesToSync = _drawingStrokes.length > 40
                    ? _drawingStrokes.sublist(_drawingStrokes.length - 40)
                    : _drawingStrokes;
                _broadcastLivekitData({
                  '_event': 'talaqqi_annotation',
                  'annotation_action': 'full_sync',
                  'all_strokes': strokesToSync.map((s) => s.toJson()).toList(),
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
          final isSenderGuru = event.participant == null || event.participant!.identity.toLowerCase().startsWith('guru');
          if (!widget.isGuru && isSenderGuru) {
            _recordTeacherHeartbeat();
          }
          try {
            final jsonStr = utf8.decode(event.data);
            final data = jsonDecode(jsonStr) as Map<String, dynamic>;
            _handleIncomingLivekitData(data, sender: event.participant);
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
                  final sId = event.participant.identity;
                  final sName = event.participant.name;
                  if (_isSpotlightedParticipant(sId, sName) ||
                      (_spotlightedStudentId == null && _spotlightedStudentName == null)) {
                    _isRemoteSantriOnline = true;
                    if (_isSpotlightedParticipant(sId, sName)) {
                      _cancelSpotlightReconnectGracePeriod();
                      _isRemoteSantriCameraOn = true;
                      if (widget.isGuru) {
                        _remoteVideoTrack = vTrack;
                      }
                    }
                  } else {
                    _isRemoteSantriOnline = true;
                  }
                }
                if (widget.isGuru && isSantri) {
                  _upsertHalaqohParticipant(
                    rawId: event.participant.identity,
                    name: event.participant.name.isNotEmpty ? event.participant.name : 'Santri',
                    isOnline: true,
                    isCameraOn: true,
                    isSpotlighted: _isSpotlightedParticipant(event.participant.identity, event.participant.name),
                  );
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
              } else if (event.track is AudioTrack) {
                if (widget.isGuru && isSantri) {
                  final sId = event.participant.identity;
                  final sName = event.participant.name;
                  _upsertHalaqohParticipant(
                    rawId: sId,
                    name: sName.isNotEmpty ? sName : 'Santri',
                    isOnline: true,
                    isMicOn: true,
                    isSpotlighted: _isSpotlightedParticipant(sId, sName),
                  );
                  if (_isSpotlightedParticipant(sId, sName)) {
                    _isRemoteSantriMicOn = true;
                  }
                } else if (!widget.isGuru && isGuru) {
                  _isRemoteGuruMicOn = true;
                }
                final pKey = _normalizeParticipantKey(event.participant.identity);
                final pNameKey = _normalizeParticipantKey(event.participant.name);
                for (final p in _halaqohRoster.values) {
                  final itemKey = _normalizeParticipantKey(p.id);
                  final itemNameKey = _normalizeParticipantKey(p.name);
                  if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
                    p.isMicOn = true;
                  }
                }
              }
            });
          }
        })
        ..on<TrackUnsubscribedEvent>((event) {
          // Jangan men-null-kan _remoteVideoTrack di sini karena adaptive stream
          // WebRTC sering unsubscribe sementara (flicker).
          /*
          if (mounted) {
            setState(() {
              if (event.track == _remoteVideoTrack) {
                _remoteVideoTrack = null;
              }
            });
          }
          */
        })
        ..on<TrackMutedEvent>((event) {
          final isLocal = event.participant is LocalParticipant ||
              (room.localParticipant != null &&
                  event.participant.identity == room.localParticipant!.identity);
          if (isLocal) {
            if (event.publication.kind == TrackType.AUDIO && mounted) {
              if (_isMicOn) {
                setState(() {
                  _isMicOn = false;
                });
                SupabaseService.sendStudentInteraction(
                  orgId: _effectiveOrgId,
                  santriName: widget.santriName,
                  handRaised: _isHandRaised,
                  micOn: false,
                  cameraOn: _isCameraOn,
                );
              }
            } else if (event.publication.kind == TrackType.VIDEO && mounted) {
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
            if (event.publication.kind == TrackType.AUDIO && mounted) {
              if (!_isMicOn) {
                setState(() {
                  _isMicOn = true;
                });
                SupabaseService.sendStudentInteraction(
                  orgId: _effectiveOrgId,
                  santriName: widget.santriName,
                  handRaised: _isHandRaised,
                  micOn: true,
                  cameraOn: _isCameraOn,
                );
              }
            } else if (event.publication.kind == TrackType.VIDEO && mounted) {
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
                final sName = event.participant.name;
                final sId = event.participant.identity;
                if (_isSpotlightedParticipant(sId, sName)) {
                  _cancelSpotlightReconnectGracePeriod();
                  _isRemoteSantriOnline = true;
                  _isRemoteSantriCameraOn = true;
                  if (widget.isGuru && event.publication.track is VideoTrack) {
                    _remoteVideoTrack = event.publication.track as VideoTrack;
                  }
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
              // Subscribe ke track remote agar TrackSubscribedEvent terpicu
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

          // Catatan: Abaikan TrackUnpublishedEvent untuk remote participant di Flutter Web.
          // Event ini bisa ter-trigger secara keliru oleh WebRTC adaptive streaming saat 
          // bandwidth drop. Penutupan kamera secara riil dan UI state ditangani sepenuhnya
          // lewat DataChannel event 'camera_toggle'.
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
                final isSpotlight = _isSpotlightedParticipant(sId, sName);
                if (isSpotlight) {
                  _cancelSpotlightReconnectGracePeriod();
                  _remoteSantriName = sName;
                }
                _upsertHalaqohParticipant(
                  rawId: sId,
                  name: sName,
                  joinedAt: DateTime.now(),
                  isOnline: true,
                  isSpotlighted: isSpotlight,
                );
                if (isSpotlight) {
                  _remoteSantriName = sName;
                }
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
              _syncHalaqohRosterToSession();
              final isSpotlight = _isSpotlightedParticipant(event.participant.identity, event.participant.name);
              if (isSpotlight && _spotlightedStudentId != null) {
                _broadcastLivekitData({
                  '_event': 'halaqoh_spotlight',
                  'action': 'start',
                  'target_id': _spotlightedStudentId,
                  'target_name': _spotlightedStudentName,
                });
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
                final strokesToSync = _drawingStrokes.length > 40
                    ? _drawingStrokes.sublist(_drawingStrokes.length - 40)
                    : _drawingStrokes;
                _broadcastLivekitData({
                  '_event': 'talaqqi_annotation',
                  'annotation_action': 'full_sync',
                  'all_strokes': strokesToSync.map((s) => s.toJson()).toList(),
                });
              }
            } else if (!widget.isGuru) {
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
                if (event.participant.name.isNotEmpty) {
                  _removeHalaqohParticipant(event.participant.name);
                }
                _reconcileHalaqohRosterWithLivekit();
                final isSpotlight = _isSpotlightedParticipant(event.participant.identity, event.participant.name);
                if (isSpotlight) {
                  // Toleransi Reconnection: Jangan hapus ID spotlight seketika saat santri tidak sengaja terputus.
                  // Berikan grace period 45 detik agar jika santri masuk lagi, spotlight langsung pulih.
                  _isRemoteSantriOnline = false;
                  _isRemoteSantriCameraOn = false;
                  _remoteVideoTrack = null;
                  _startSpotlightReconnectGracePeriod();
                } else {
                  final hasSantri = _effectiveHalaqohParticipantCount > 0;
                  _isRemoteSantriOnline = hasSantri;
                  if (!hasSantri) {
                    _isRemoteSantriCameraOn = false;
                    _remoteVideoTrack = null;
                    _remoteSantriName = '';
                  }
                }
                _syncHalaqohRosterToSession();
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
            if (widget.isGuru) {
              _syncHalaqohRosterToSession();
            }
          }
        })
        ..on<ParticipantConnectionQualityUpdatedEvent>((event) {
          if (mounted) {
            final isLocal = event.participant is LocalParticipant || 
                (room.localParticipant != null && event.participant.identity == room.localParticipant!.identity);
            
            final quality = event.connectionQuality;
            final isPoor = quality == ConnectionQuality.poor || quality == ConnectionQuality.lost;
            
            if (isLocal) {
              setState(() { _localConnectionQuality = quality; });
              if (isPoor && _isCameraOn) {
                final now = DateTime.now();
                if (_lastPoorNetworkWarning == null || now.difference(_lastPoorNetworkWarning!).inSeconds > 30) {
                  _lastPoorNetworkWarning = now;
                  unawaited(_toggleCamera().then((_) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Row(
                            children: [
                              const Icon(Icons.signal_cellular_connected_no_internet_4_bar, color: Colors.white, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Sinyal Anda melemah. Kamera Anda dimatikan otomatis untuk menstabilkan suara.',
                                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          duration: const Duration(seconds: 4),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: Colors.orange.shade800,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      );
                    }
                  }));
                }
              }
            } else {
              setState(() { _remoteConnectionQuality = quality; });
              if (isPoor) {
                final now = DateTime.now();
                if (_lastPoorNetworkWarning == null || now.difference(_lastPoorNetworkWarning!).inSeconds > 30) {
                  _lastPoorNetworkWarning = now;
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Icon(Icons.signal_cellular_connected_no_internet_4_bar, color: Colors.white, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Sinyal lawan bicara melemah. Kamera ditutup otomatis agar suara tilawah tetap stabil.',
                              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      duration: const Duration(seconds: 4),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: Colors.orange.shade800,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  );
                }
              }
            }
          }
        });

      // Periksa peserta & track yang mungkin sudah ada di room saat kita bergabung
      for (final p in room.remoteParticipants.values) {
        final isSantri = p.identity.startsWith('santri');
        final isGuru = p.identity.startsWith('guru') || (!isSantri);
        if (widget.isGuru && isSantri) {
          _isRemoteSantriOnline = true;
          _remoteConnectionQuality = p.connectionQuality;
          final sName = p.name.isNotEmpty ? p.name : 'Santri';
          final sId = p.identity;
          final isSpotlight = _isSpotlightedParticipant(sId, sName);
          _upsertHalaqohParticipant(
            rawId: sId,
            name: sName,
            joinedAt: DateTime.now(),
            isOnline: true,
            isSpotlighted: isSpotlight,
            connectionQuality: p.connectionQuality,
          );
          if (isSpotlight) {
            _remoteSantriName = sName;
          }
        } else if (!widget.isGuru && isGuru) {
          _isRemoteGuruLive = true;
          _isTeacherTemporaryAway = false;
          _isTeacherReconnecting = false;
          _remoteConnectionQuality = p.connectionQuality;
          if (p.name.isNotEmpty) _remoteGuruName = p.name;
        }
        for (final pub in p.videoTrackPublications) {
          if (!pub.subscribed) {
            // Pastikan semua track remote di-subscribe
            unawaited(pub.subscribe());
          }
          final isSpotlight = _isSpotlightedParticipant(p.identity, p.name);
          if (pub.subscribed && pub.track is VideoTrack) {
            if (!widget.isGuru && isGuru) {
              _remoteVideoTrack = pub.track as VideoTrack;
              _isRemoteGuruCameraOn = true;
            } else if (widget.isGuru && isSantri && isSpotlight) {
              _remoteVideoTrack = pub.track as VideoTrack;
              _isRemoteSantriCameraOn = true;
            }
          }
          final pKey = _normalizeParticipantKey(p.identity);
          final pNameKey = _normalizeParticipantKey(p.name);
          for (final hp in _halaqohRoster.values) {
            final itemKey = _normalizeParticipantKey(hp.id);
            final itemNameKey = _normalizeParticipantKey(hp.name);
            if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
              hp.isCameraOn = !pub.muted;
            }
          }
        }
        for (final pub in p.audioTrackPublications) {
          if (!pub.subscribed) {
            unawaited(pub.subscribe());
          }
          final isSpotlight = _isSpotlightedParticipant(p.identity, p.name);
          final isMicActive = !pub.muted;
          final pKey = _normalizeParticipantKey(p.identity);
          final pNameKey = _normalizeParticipantKey(p.name);
          for (final hp in _halaqohRoster.values) {
            final itemKey = _normalizeParticipantKey(hp.id);
            final itemNameKey = _normalizeParticipantKey(hp.name);
            if (itemKey == pKey || itemNameKey == pNameKey || itemKey == pNameKey || itemNameKey == pKey) {
              hp.isMicOn = isMicActive;
            }
          }
          if (widget.isGuru && isSantri && isSpotlight) {
            _isRemoteSantriMicOn = isMicActive;
          }
        }
      }

      if (widget.isGuru) {
        _syncHalaqohRosterToSession();
        _broadcastLivekitData({
          '_event': 'teacher_rejoined',
          'teacher_name': widget.guruName,
          'spotlighted_student_id': _spotlightedStudentId,
          'spotlighted_student_name': _spotlightedStudentName,
        });
        if (_spotlightedStudentId != null) {
          _broadcastLivekitData({
            '_event': 'halaqoh_spotlight',
            'action': 'start',
            'target_id': _spotlightedStudentId,
            'target_name': _spotlightedStudentName,
          });
        }
        // Kirim ulang setelah 600ms untuk memastikan santri yang DataChannel-nya baru rampung negosiasi menerimanya
        Future.delayed(const Duration(milliseconds: 600), () {
          if (mounted && _livekitRoom != null) {
            _broadcastLivekitData({
              '_event': 'teacher_rejoined',
              'teacher_name': widget.guruName,
              'spotlighted_student_id': _spotlightedStudentId,
              'spotlighted_student_name': _spotlightedStudentName,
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
        });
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
        } catch (e) {
          debugPrint('[Wasl LiveKit] Auto-enable teacher camera error: $e');
        }
      } else {
        // Santri mengirimkan notifikasi join dan state interaksi saat koneksi LiveKit siap
        _broadcastLivekitData({
          '_event': 'student_interaction',
          'action': 'join',
          'student_id': widget.santriName,
          'santri_name': widget.santriName,
          'hand_raised': _isHandRaised,
          'student_mic_on': _isMicOn,
          'student_camera_on': _isCameraOn,
        });
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && _livekitRoom != null) {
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
        });
      }

      if (mounted) {
        setState(() {
          _isLivekitConnected = true;
        });
      }
      debugPrint('[Wasl LiveKit] Terhubung ke LiveKit Room: $_effectiveRoomName');
    } catch (e) {
      debugPrint('[Wasl LiveKit] Koneksi LiveKit gagal: $e');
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

    // Guard: Jika Ustadz mengheningkan semua dan murid mencoba menyalakan mic
    if (!widget.isGuru && _isAllMuted && !_isMicOn) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.mic_off_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Ustadz sedang mengheningkan mikrofon kelas. Gunakan tombol "Tanya/Ulang" untuk meminta izin bicara.',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return;
    }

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

    if (!kIsWeb) {
      try {
        await Hardware.instance.setSpeakerphoneOn(nextState);
      } catch (e) {
        debugPrint('[Wasl LiveKit Speaker] Error toggle speaker: $e');
      }
    }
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
}
