part of 'halaqoh_talaqqi_screen.dart';

extension _HalaqohTalaqqiScreenLogicExt on _HalaqohTalaqqiScreenState {

  void _toggleControlsVisibility() {
    _onUserInteracted();
    setState(() {
      _areControlsVisible = !_areControlsVisible;
    });
  }

  // ============================================================================
  // BISUKAN SEMUA SANTRI (TOGGLE MUTE ALL) — KHUSUS GURU
  // Pendekatan dua jalur untuk keandalan maksimal:
  //   1. Server-side (LiveKit RoomServiceClient): Enforcement paksa di SFU.
  //      Santri tidak bisa mengabaikan perintah ini.
  //   2. Client-side (LiveKit Data Channel): UI santri langsung update
  //      agar indikator mic di layar mereka juga berubah secara real-time.
  // ============================================================================
  Future<void> _muteAllSantri() async {
    if (!widget.isGuru || _effectiveRoomName.isEmpty || _isMuteAllLoading) return;

    final willMute = !_isAllMuted;
    setState(() {
      _isAllMuted = willMute;
      _isMuteAllLoading = true;
      for (final p in _halaqohRoster.values) {
        p.isMicOn = !willMute;
      }
      _isRemoteSantriMicOn = !willMute;
    });

    // 1. Jalur Data Channel WebRTC (Instan <10ms)
    _broadcastLivekitData({
      '_event': 'mute_all_command',
      'muted': willMute,
      'teacher_name': widget.guruName,
    });

    // 2. Jalur Supabase Realtime Broadcast (Redundansi jaringan)
    unawaited(
      SupabaseService.broadcastMuteCommand(
        orgId: _effectiveOrgId,
        muted: willMute,
        teacherName: widget.guruName,
      ),
    );

    // 3. Jalur Server SFU (LiveKit RoomServiceClient Enforcement)
    try {
      await SupabaseService.invokeTalaqqiOrchestrator(
        action: willMute ? 'mute_all' : 'unmute_all',
        orgId: _effectiveOrgId,
        guruName: widget.guruName,
        roomName: _effectiveRoomName,
      ).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('[Wasl MuteAll] Orchestrator warning: $e');
    }

    if (mounted) {
      setState(() => _isMuteAllLoading = false);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                willMute ? Icons.mic_off_rounded : Icons.mic_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(
                willMute
                    ? 'Semua santri telah dibisukan.'
                    : 'Semua santri diizinkan bicara kembali.',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          backgroundColor: willMute ? const Color(0xFFDC2626) : const Color(0xFF0D9488),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  String _normalizeParticipantKey(String rawIdOrName) {
    var key = rawIdOrName.trim().toLowerCase();
    if (key.startsWith('santri_')) {
      key = key.substring(7);
    } else if (key.startsWith('santri')) {
      key = key.substring(6);
    }
    // Suffix check: jika formatnya santri_<nama>_<suffix4char> (misal: santri_ahmad_ab12 atau ahmad_ab12)
    final parts = key.split('_');
    if (parts.length > 1 && parts.last.length == 4) {
      key = parts.sublist(0, parts.length - 1).join('_');
    }
    return key.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  String _canonicalStudentKey(String rawId, String name) {
    if (name.trim().isNotEmpty && name.trim().toLowerCase() != 'santri') {
      final k = _normalizeParticipantKey(name);
      if (k.isNotEmpty) return k;
    }
    return _normalizeParticipantKey(rawId);
  }

  int get _effectiveHalaqohParticipantCount {
    final uniqueKeys = <String>{};
    for (final p in _halaqohRoster.values) {
      if (p.isOnline) {
        final k = _canonicalStudentKey(p.id, p.name);
        if (k.isNotEmpty) uniqueKeys.add(k);
      }
    }
    return uniqueKeys.length;
  }

  void _reconcileHalaqohRosterWithLivekit() {
    if (!widget.isGuru || _livekitRoom == null || !_isLivekitConnected) return;
    final activeRemoteSantri = _livekitRoom!.remoteParticipants.values
        .where((p) => p.identity.startsWith('santri'))
        .toList();

    // Hapus ghost santri yang WebRTC connection-nya sudah tidak ada di room LiveKit
    _halaqohRoster.removeWhere((k, p) {
      final isStillConnected = activeRemoteSantri.any((remote) =>
          _isSameHalaqohParticipant(remote.identity, k) ||
          _isSameHalaqohParticipant(remote.name, p.name) ||
          _isSameHalaqohParticipant(remote.identity, p.id));
      return !isStillConnected;
    });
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
    final displayName = name.trim().isNotEmpty && name.trim().toLowerCase() != 'santri'
        ? name.trim()
        : (rawId.trim().isNotEmpty ? rawId.trim() : 'Santri');

    final key = _canonicalStudentKey(rawId, name);
    if (key.isEmpty) return;

    // Cari apakah ada existing entry yang cocok di _halaqohRoster (baik key sama atau match via _isSameHalaqohParticipant)
    String? matchedKey;
    if (_halaqohRoster.containsKey(key)) {
      matchedKey = key;
    } else {
      for (final existingKey in _halaqohRoster.keys) {
        final existing = _halaqohRoster[existingKey]!;
        if (_isSameHalaqohParticipant(existingKey, key) ||
            _isSameHalaqohParticipant(existing.name, displayName) ||
            _isSameHalaqohParticipant(existing.id, rawId)) {
          matchedKey = existingKey;
          break;
        }
      }
    }

    if (matchedKey != null) {
      final p = _halaqohRoster[matchedKey]!;
      p.isOnline = isOnline;
      if (displayName.isNotEmpty && (p.name.isEmpty || p.name.toLowerCase() == 'santri')) {
        p.name = displayName;
      }
      if (isHandRaised != null) p.isHandRaised = isHandRaised;
      if (isMicOn != null) p.isMicOn = isMicOn;
      if (isCameraOn != null) p.isCameraOn = isCameraOn;
      if (isSpotlighted != null) p.isSpotlighted = isSpotlighted;
      if (connectionQuality != null) p.connectionQuality = connectionQuality;

      // Migrasikan ke canonical key jika belum sama
      if (matchedKey != key) {
        _halaqohRoster.remove(matchedKey);
        _halaqohRoster[key] = p;
      }
    } else {
      _halaqohRoster[key] = HalaqohParticipant(
        id: key,
        name: displayName.isNotEmpty ? displayName : 'Santri',
        joinedAt: joinedAt ?? DateTime.now(),
        isHandRaised: isHandRaised ?? false,
        isMicOn: isMicOn ?? false,
        isCameraOn: isCameraOn ?? false,
        isSpotlighted: isSpotlighted ?? (_spotlightedStudentId != null && _isSameHalaqohParticipant(_spotlightedStudentId!, key)),
        isOnline: isOnline,
        connectionQuality: connectionQuality ?? ConnectionQuality.unknown,
      );
    }
  }

  void _removeHalaqohParticipant(String rawIdOrName) {
    if (rawIdOrName.trim().isEmpty) return;
    final key = _normalizeParticipantKey(rawIdOrName);
    _halaqohRoster.remove(key);
    _halaqohRoster.removeWhere((k, v) =>
        k == key ||
        _isSameHalaqohParticipant(k, rawIdOrName) ||
        _isSameHalaqohParticipant(v.id, rawIdOrName) ||
        _isSameHalaqohParticipant(v.name, rawIdOrName));
  }

  bool _isSameHalaqohParticipant(String rawA, String rawB) {
    final a = _normalizeParticipantKey(rawA);
    final b = _normalizeParticipantKey(rawB);
    if (a.isEmpty || b.isEmpty) return false;
    return a == b || a.contains(b) || b.contains(a);
  }

  bool _rosterHasParticipant({required String rawId, required String name}) {
    final idKey = _normalizeParticipantKey(rawId);
    final nameKey = _normalizeParticipantKey(name);
    if (idKey.isNotEmpty && _halaqohRoster.containsKey(idKey)) return true;
    if (nameKey.isNotEmpty && _halaqohRoster.containsKey(nameKey)) return true;
    return _halaqohRoster.values.any((p) =>
        _isSameHalaqohParticipant(p.id, rawId) ||
        _isSameHalaqohParticipant(p.name, rawId) ||
        _isSameHalaqohParticipant(p.id, name) ||
        _isSameHalaqohParticipant(p.name, name));
  }

  bool _isSpotlightedParticipant(String rawId, String name) {
    final spotId = _spotlightedStudentId ?? '';
    final spotName = _spotlightedStudentName ?? '';
    if (spotId.isEmpty && spotName.isEmpty) return false;
    return _isSameHalaqohParticipant(rawId, spotId) ||
        _isSameHalaqohParticipant(name, spotId) ||
        _isSameHalaqohParticipant(rawId, spotName) ||
        _isSameHalaqohParticipant(name, spotName);
  }

  void _syncHalaqohRosterToSession() {
    if (!widget.isGuru || _isEndingSessionForAll || _effectiveOrgId.isEmpty) return;
    _reconcileHalaqohRosterWithLivekit();
    unawaited(
      SupabaseService.setTalaqqiSessionState(
        orgId: _effectiveOrgId,
        teacherName: widget.guruName,
        roomName: _effectiveRoomName,
        isLive: true,
        classType: widget.classType,
        halaqohTitle: widget.halaqohTitle ?? 'Kelas Halaqoh',
        surahNumber: _currentSurahNumber,
        surahName: _currentSurahName,
        isMushafOpen: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.mushaf,
        isWhiteboard: _isMushafOpen && _canvasMode == TalaqqiCanvasMode.whiteboard,
        canvasMode: _canvasMode.name,
        activePdfUrl: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.publicUrl : null,
        activePdfName: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.fileName : null,
        activePdfId: (_canvasMode == TalaqqiCanvasMode.pdf && _isMushafOpen) ? _activePdf?.id : null,
        fontMultiplier: _mushafFontSizeMultiplier,
        activeStudentCount: _effectiveHalaqohParticipantCount,
        activeStudentName: _spotlightedStudentName ?? '',
        spotlightedStudentId: _spotlightedStudentId,
        spotlightedStudentName: _spotlightedStudentName,
      ),
    );
  }

  void _startSpotlightReconnectGracePeriod() {
    if (!widget.isGuru) return;
    _spotlightGraceTimer?.cancel();
    _spotlightGraceTimer = Timer(const Duration(seconds: 45), () {
      if (mounted && widget.isGuru && !_isRemoteSantriOnline) {
        setState(() {
          _spotlightedStudentId = null;
          _spotlightedStudentName = null;
          for (final p in _halaqohRoster.values) {
            p.isSpotlighted = false;
          }
        });
        _syncHalaqohRosterToSession();
      }
    });
  }

  void _cancelSpotlightReconnectGracePeriod() {
    _spotlightGraceTimer?.cancel();
    _spotlightGraceTimer = null;
  }

  void _applyHalaqohStudentLeave({required String rawId, required String name}) {
    final leaveKey = rawId.isNotEmpty ? rawId : name;
    final isSpotlight = _isSpotlightedParticipant(rawId, name);
    setState(() {
      _removeHalaqohParticipant(leaveKey);
      if (name.isNotEmpty && name != leaveKey) {
        _removeHalaqohParticipant(name);
      }
      if (rawId.isNotEmpty && rawId != leaveKey) {
        _removeHalaqohParticipant(rawId);
      }
      _reconcileHalaqohRosterWithLivekit();
      if (isSpotlight) {
        // Toleransi Reconnection: Jangan langsung null-kan spotlight saat santri tidak sengaja
        // keluar atau mengalami gangguan sinyal. Berikan grace period 45 detik agar jika
        // santri masuk lagi, panggung Dual Stage dan kamera santri langsung tersambung kembali.
        _isRemoteSantriOnline = false;
        _isRemoteSantriCameraOn = false;
        _remoteVideoTrack = null;
        _startSpotlightReconnectGracePeriod();
      } else {
        if (_effectiveHalaqohParticipantCount == 0) {
          _isRemoteSantriOnline = false;
          _isRemoteSantriCameraOn = false;
          _remoteVideoTrack = null;
        }
      }
    });
    _syncHalaqohRosterToSession();
  }

  void _startTeacherWatchdog() {
    _teacherWatchdogTimer?.cancel();
    _teacherWatchdogTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || widget.isGuru) return;
      if (_lastTeacherHeartbeatReceivedTime == 0) return;
      if (_isEndingSessionForAll || _isTeacherTemporaryAway) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      final diff = now - _lastTeacherHeartbeatReceivedTime;

      // Jika tidak ada detak sinyal dari Ustadz lebih dari 90 detik, akhiri sesi otomatis
      if (diff > 90000) {
        _reconnectTimer?.cancel();
        _handleSessionEndedByTeacher(force: true);
        return;
      }

      // Jika tidak ada detak sinyal dari Ustadz lebih dari 15 detik
      if (diff > 15000) {
        if (!_isTeacherReconnecting) {
          setState(() {
            _isRemoteGuruLive = false;
            // JANGAN mengubah _isRemoteGuruCameraOn = false
            // JANGAN set _remoteVideoTrack = null agar saat reconnect tidak perlu re-render VideoTrackRenderer
            _isTeacherReconnecting = true;
            _teacherDisconnectedSeconds = (diff / 1000).floor();
          });
          _reconnectTimer?.cancel();
          _reconnectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
            if (mounted) {
              setState(() => _teacherDisconnectedSeconds++);
              if (_teacherDisconnectedSeconds >= 90) {
                timer.cancel();
                _handleSessionEndedByTeacher(force: true);
              }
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

    if (action == 'start_stroke' || action == 'update_stroke') {
      if (data['stroke'] != null) {
        _currentDrawingStroke = DrawingStroke.fromJson(Map<String, dynamic>.from(data['stroke']));
        _canvasUpdateNotifier.value++;
      }
      return;
    }

    setState(() {
      if (action == 'add_stroke' && data['stroke'] != null) {
        final newStroke = DrawingStroke.fromJson(Map<String, dynamic>.from(data['stroke']));
        _drawingStrokes.removeWhere((s) => s.id == newStroke.id);
        _drawingStrokes.add(newStroke);
        _currentDrawingStroke = null;
        _canvasUpdateNotifier.value++;
      } else if (action == 'erase_stroke' && data['erased_id'] != null) {
        _drawingStrokes.removeWhere((s) => s.id == data['erased_id']);
        _canvasUpdateNotifier.value++;
      } else if (action == 'clear_all') {
        _drawingStrokes.clear();
        _currentDrawingStroke = null;
        _canvasUpdateNotifier.value++;
      } else if (action == 'full_sync' && data['all_strokes'] != null) {
        final list = (data['all_strokes'] as List<dynamic>)
            .map((s) => DrawingStroke.fromJson(Map<String, dynamic>.from(s)))
            .toList();
        _drawingStrokes = list;
        _currentDrawingStroke = null;
        _canvasUpdateNotifier.value++;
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
      final active = await SupabaseService.fetchActiveSession(_effectiveOrgId);
      if (active != null &&
          active['room_name'] != null &&
          !active['room_name'].toString().endsWith('_closed') &&
          active['is_live'] == true) {
        _effectiveRoomName = active['room_name'].toString();

        // Pulihkan santri yang sedang di-spotlight jika Ustadz re-entry (misal: keluar sementara lalu masuk lagi)
        if (active['spotlighted_student_id'] != null &&
            (active['spotlighted_student_id'] as String).trim().isNotEmpty) {
          final spotId = (active['spotlighted_student_id'] as String).trim();
          final spotName = active['spotlighted_student_name'] as String?;
          _spotlightedStudentId = spotId;
          _spotlightedStudentName = spotName;
          _isRemoteSantriOnline = true;
          if (spotName != null && spotName.isNotEmpty) {
            _remoteSantriName = spotName;
          }
        }

        // Pulihkan surah & mushaf state jika ada
        final surahNum = (active['current_surah_number'] != null
            ? int.tryParse(active['current_surah_number'].toString())
            : null);
        if (surahNum != null && surahNum != _currentSurahNumber) {
          _currentSurahNumber = surahNum;
          if (active['current_surah_name'] != null) {
            _currentSurahName = active['current_surah_name'].toString();
          }
          await _loadSurahVerses(surahNum, broadcast: false);
        }
        final fontMult = (active['font_multiplier'] as num?)?.toDouble();
        if (fontMult != null && fontMult >= 0.8 && fontMult <= 1.8) {
          _mushafFontSizeMultiplier = fontMult;
        }
        if (active['is_mushaf_open'] == true) {
          _isMushafOpen = true;
          if (active['canvas_mode'] == 'whiteboard') {
            _canvasMode = TalaqqiCanvasMode.whiteboard;
          } else {
            _canvasMode = TalaqqiCanvasMode.mushaf;
          }
        }
      } else if (_effectiveRoomName.isEmpty || _effectiveRoomName.contains('_room') || _effectiveRoomName.endsWith('_closed')) {
        if (_currentSessionId.isEmpty) {
          _currentSessionId = const Uuid().v4().replaceAll('-', '').substring(0, 8);
        }
        _effectiveRoomName = 'halaqoh_${_effectiveOrgId}_$_currentSessionId';
      }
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
              _applyHalaqohStudentLeave(rawId: sId, name: sName);
              return;
            }

            // Heartbeat sisa dari santri yang sudah keluar tidak boleh menghidupkan ghost roster.
            if (action == 'heartbeat' && !_rosterHasParticipant(rawId: sId, name: sName)) {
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
                      ? _effectiveHalaqohParticipantCount
                      : (_isRemoteSantriOnline ? 1 : 0),
                  activeStudentName: _effectiveClassType == 'halaqoh'
                      ? (_spotlightedStudentName ?? '')
                      : (_isRemoteSantriOnline ? _remoteSantriName : ''),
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
                final strokesToSync = _drawingStrokes.length > 40
                    ? _drawingStrokes.sublist(_drawingStrokes.length - 40)
                    : _drawingStrokes;
                _broadcastLivekitData({
                  '_event': 'talaqqi_annotation',
                  'annotation_action': 'full_sync',
                  'all_strokes': strokesToSync.map((s) => s.toJson()).toList(),
                });
              }

              if (!wasOnline) {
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
            ? _effectiveHalaqohParticipantCount
            : (_isRemoteSantriOnline ? 1 : 0),
        activeStudentName: _effectiveClassType == 'halaqoh'
            ? (_spotlightedStudentName ?? '')
            : (_isRemoteSantriOnline ? _remoteSantriName : ''),
        spotlightedStudentId: _spotlightedStudentId,
        spotlightedStudentName: _spotlightedStudentName,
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
              ? _effectiveHalaqohParticipantCount
              : (_isRemoteSantriOnline ? 1 : 0),
          activeStudentName: _effectiveClassType == 'halaqoh'
              ? (_spotlightedStudentName ?? '')
              : (_isRemoteSantriOnline ? _remoteSantriName : ''),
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
        onMuteAllCommand: (data) {
          _handleIncomingLivekitData({
            '_event': 'mute_all_command',
            ...data,
          });
        },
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
        }, reliable: false);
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
        }, reliable: true);
      }
      _laserFadeTimer?.cancel();
      _laserFadeTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) {
          _activeLaserData = null;
          _canvasUpdateNotifier.value++;
        }
      });
    }
  }

  void _onStrokeStart(DrawingStroke stroke) {
    _onUserInteracted();
    _currentDrawingStroke = stroke;
    _canvasUpdateNotifier.value++;
    if (widget.isGuru) {
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'start_stroke',
        'stroke': stroke.toJson(),
      }, reliable: false);
    }
  }

  void _onStrokeUpdate(DrawingStroke stroke) {
    _currentDrawingStroke = stroke;
    _canvasUpdateNotifier.value++;
    if (widget.isGuru) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastStrokeBroadcastTime > 33) {
        _lastStrokeBroadcastTime = now;
        _broadcastLivekitData({
          '_event': 'talaqqi_annotation',
          'annotation_action': 'update_stroke',
          'stroke': stroke.toJson(),
        }, reliable: false);
      }
    }
  }

  void _onStrokeEnd(DrawingStroke stroke) {
    setState(() {
      _drawingStrokes.add(stroke);
      _currentDrawingStroke = null;
      _canvasUpdateNotifier.value++;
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
      }, reliable: true);
    }
  }

  void _onStrokeErased(String strokeId) {
    _onUserInteracted();
    setState(() {
      _drawingStrokes.removeWhere((s) => s.id == strokeId);
      _canvasUpdateNotifier.value++;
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
      }, reliable: true);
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
      _canvasUpdateNotifier.value++;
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
      }, reliable: true);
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
      _canvasUpdateNotifier.value++;
    });
    if (widget.isGuru) {
      final strokesToSync = _drawingStrokes.length > 40
          ? _drawingStrokes.sublist(_drawingStrokes.length - 40)
          : _drawingStrokes;
      SupabaseService.syncTalaqqiAnnotation(
        orgId: _effectiveOrgId,
        action: 'full_sync',
        allStrokes: strokesToSync.map((s) => s.toJson()).toList(),
      );
      _broadcastLivekitData({
        '_event': 'talaqqi_annotation',
        'annotation_action': 'full_sync',
        'all_strokes': strokesToSync.map((s) => s.toJson()).toList(),
      }, reliable: true);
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
        _cancelSpotlightReconnectGracePeriod();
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
        _cancelSpotlightReconnectGracePeriod();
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
    _muteAllSantri();
  }

  void _showHalaqohRosterSheet() {
    _onUserInteracted();
    _reconcileHalaqohRosterWithLivekit();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final uniqueMap = <String, HalaqohParticipant>{};
            for (final p in _halaqohRoster.values) {
              if (!p.isOnline) continue;
              final normKey = _canonicalStudentKey(p.id, p.name);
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


  void _showHalaqohRoomFullDialog(int currentCount) {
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
              child: const Icon(Icons.groups_rounded, color: Color(0xFFF59E0B), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Kelas Halaqoh Penuh',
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
          'Kelas ini sudah mencapai batas $_kHalaqohMaxSantri santri ($currentCount hadir). Mohon menunggu hingga ada kursi kosong, lalu coba gabung kembali.',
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

    SupabaseService.untrackStudentPresence(_effectiveOrgId);

    // 3. Langsung tutup layar Halaqoh dan kembali ke Beranda Santri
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
                  'Ustadz telah menyelesaikan sesi kelas Halaqoh.',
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
                          activeStudentCount: _effectiveHalaqohParticipantCount,
                          activeStudentName: _spotlightedStudentName ?? '',
                          spotlightedStudentId: _spotlightedStudentId,
                          spotlightedStudentName: _spotlightedStudentName,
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
                        'room_name': 'halaqoh_${_effectiveOrgId}_closed',
                      });

                      Navigator.pop(dialogCtx);

                      // 2. AUTO-CLEANUP: Hapus room dari server LiveKit secara paksa via orchestrator.
                      // Santri yang masih terhubung akan mendapat RoomDisconnectedEvent seketika
                      // tanpa perlu menunggu heartbeat timeout (~5 menit).
                      final roomToClose = _effectiveRoomName;
                      unawaited(
                        SupabaseService.invokeTalaqqiOrchestrator(
                          action: 'end_class',
                          orgId: _effectiveOrgId,
                          guruName: widget.guruName,
                          roomName: roomToClose,
                        ).timeout(
                          const Duration(seconds: 10),
                          onTimeout: () => {},
                        ).catchError((e) {
                          debugPrint('[Wasl EndClass] end_class orchestrator error (non-fatal): $e');
                          return <String, dynamic>{};
                        }),
                      );

                      // 3. Kirim update sesi mati ke Supabase DB & Realtime Channel
                      try {
                        await SupabaseService.setTalaqqiSessionState(
                          orgId: _effectiveOrgId,
                          teacherName: widget.guruName,
                          roomName: 'halaqoh_${_effectiveOrgId}_closed',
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

                      // 4. Auto-cleanup file PDF di Supabase Storage untuk menghemat kuota
                      unawaited(
                        PdfStorageService.cleanupSessionPdfs(_effectiveOrgId),
                      );

                      // 5. Kembali ke Beranda Guru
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
                            'student_id': widget.santriName,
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
}
