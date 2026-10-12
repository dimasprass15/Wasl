part of 'private_talaqqi_screen.dart';

extension _PrivateTalaqqiScreenLivekitExt on _PrivateTalaqqiScreenState {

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

        // ─────────────────────────────────────────────────────────────────
        // Perintah Bisukan/Izinkan Semua dari Ustadz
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
                debugPrint('[Wasl LiveKit Private] setMicrophoneEnabled error: $e');
              }
            }

            SupabaseService.sendStudentInteraction(
              orgId: _effectiveOrgId,
              santriName: widget.santriName,
              handRaised: _isHandRaised,
              micOn: !shouldBeMuted,
              cameraOn: _isCameraOn,
            );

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
                              ? '$teacherName membisukan mic Anda. Silakan dengarkan.'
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



      late Room room;
      try {
        debugPrint('[Wasl Edge Function] Meminta token dari talaqqi_orchestrator...');
        final response = await SupabaseService.invokeTalaqqiOrchestrator(
          action: widget.isGuru ? 'start_class' : 'join_class',
          orgId: effectiveOrgId,
          guruName: widget.guruName,
          santriName: !widget.isGuru ? widget.santriName : null,
          classType: widget.classType,
          halaqohTitle: null,
        );
        
        final token = response['token'];
        final livekitUrl = response['livekitUrl'];
        _effectiveRoomName = response['roomName'];
        
        debugPrint('[Wasl LiveKit] Token didapat. Mencoba koneksi ke server: $livekitUrl');
        room = await LivekitService.connectToRoom(
          livekitUrl: livekitUrl,
          token: token,
        ).timeout(const Duration(seconds: 8));
        
        debugPrint('[Wasl LiveKit] Sukses terkoneksi!');
      } catch (e) {
        debugPrint('[Wasl Edge Function] Gagal konek: $e');
        await releaseClaimedPrivateSeatIfSelf();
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
        await releaseClaimedPrivateSeatIfSelf();
        await room.disconnect();
        await room.dispose();
        return;
      }

      final identity = widget.isGuru
          ? 'guru_${widget.guruName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}'
          : 'santri_${widget.santriName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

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

              if (widget.isGuru && isSantri) {
                _isRemoteSantriOnline = true;
                final sName = event.participant.name.isNotEmpty ? event.participant.name : 'Santri';
                _upsertHalaqohParticipant(
                  rawId: event.participant.identity,
                  name: sName,
                  isOnline: true,
                );
                if (widget.classType == 'private') {
                  _setPrivateOccupied(true, studentName: _privatePresentSantriName());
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

            if (widget.isGuru && !isLocal && event.participant.identity.startsWith('santri')) {
              _isRemoteSantriOnline = true;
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
                if (event.participant.name.isNotEmpty) {
                  _removeHalaqohParticipant(event.participant.name);
                }
                _reconcileHalaqohRosterWithLivekit();
                if (_spotlightedStudentId != null && _isSameHalaqohParticipant(_spotlightedStudentId!, event.participant.identity)) {
                  _spotlightedStudentId = null;
                  _spotlightedStudentName = null;
                }
                final hasSantri = _effectiveHalaqohParticipantCount > 0 || _hasLivekitRemoteSantri();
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
        if (!widget.isGuru && isGuru) {
          _isRemoteGuruLive = true;
          _remoteConnectionQuality = p.connectionQuality;
          if (p.name.isNotEmpty) _remoteGuruName = p.name;
          for (final pub in p.videoTrackPublications) {
            if (!pub.subscribed) {
              // Pastikan track remote guru di-subscribe agar santri bisa melihat kamera guru
              unawaited(pub.subscribe());
            }
            if (pub.subscribed && pub.track is VideoTrack) {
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
            '_event': 'camera_toggle',
            'camera_on': true,
            'is_guru': true,
          });
          
          unawaited(() async {
            for (int i = 0; i < 3; i++) {
              await Future<void>.delayed(Duration(milliseconds: 500 + (i * 500)));
              if (!mounted || _livekitRoom == null) return;
              _broadcastLivekitData({
                '_event': 'teacher_rejoined',
                'request_media': true,
              });
              await _adoptExistingPrivateSantri(_livekitRoom!);
            }
            if (mounted && widget.classType == 'private' && !_isRemoteSantriOnline) {
              _clearPrivateSantriLocally();
              await SupabaseService.updateSessionOccupied(
                orgId: _effectiveOrgId,
                isOccupied: false,
                studentName: '',
              );
            }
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
      debugPrint('[Wasl LiveKit] Terhubung ke LiveKit Room: $_effectiveRoomName');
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
