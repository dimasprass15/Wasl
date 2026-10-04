part of 'private_talaqqi_screen.dart';

extension _PrivateTalaqqiScreenVideoGrid on _PrivateTalaqqiScreenState {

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
  // KARTU PESERTA TALAQQI (GURU / SANTRI)
  // ============================================================================
  Widget _buildParticipantCard({
    required BuildContext context,
    required bool isTeacher,
    bool isCompact = false,
  }) {
    final isSelf = _isSelfForRole(isTeacher: isTeacher);
    final name = _getNameForRole(isTeacher: isTeacher);
    final isMicActive = _isMicActiveForRole(isTeacher: isTeacher);
    final videoTrack = _getVideoTrackForRole(isTeacher: isTeacher);

    final targetKey = _normalizeParticipantKey(_spotlightedStudentId ?? _spotlightedStudentName ?? '');
    final isHandRaised = !isTeacher &&
        (widget.isGuru
            ? (_halaqohRoster[targetKey]?.isHandRaised ?? _isRemoteSantriHandRaised)
            : (_isSpotlightedByTeacher ? _isHandRaised : false));

    final connQuality = isSelf
        ? _localConnectionQuality
        : (isTeacher
            ? _remoteConnectionQuality
            : (_halaqohRoster[targetKey]?.connectionQuality ?? _remoteConnectionQuality));

    final isReconnecting = isTeacher && _isTeacherReconnecting;

    final avatarStatusText = isSelf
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
                    : 'Menunggu Santri...')));

    return TalaqqiParticipantCard(
      isTeacher: isTeacher,
      isCompact: isCompact,
      isSelf: isSelf,
      name: name,
      roleBadgeText: isTeacher ? 'Ustadz' : (widget.classType == 'halaqoh' ? 'Santri Tilawah' : 'Santri'),
      isMicActive: isMicActive,
      videoTrack: videoTrack,
      videoKey: isTeacher ? _teacherVideoKey : _studentVideoKey,
      isHandRaised: isHandRaised,
      connectionQuality: connQuality,
      isReconnecting: isReconnecting,
      avatarStatusText: avatarStatusText,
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
}
