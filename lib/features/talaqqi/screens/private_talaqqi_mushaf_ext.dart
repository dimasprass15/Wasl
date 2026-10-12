part of 'private_talaqqi_screen.dart';

extension _PrivateTalaqqiScreenMushafExt on _PrivateTalaqqiScreenState {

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
                ? _effectiveHalaqohParticipantCount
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
            ? _effectiveHalaqohParticipantCount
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
            ? _effectiveHalaqohParticipantCount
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
                                final ayatStrokes = _drawingStrokes
                                    .where((s) =>
                                        s.surahNumber == _currentSurahNumber &&
                                        s.ayahNumber == ayat.ayat)
                                    .toList();
                                final currentStrokeIsForThisAyah = _currentDrawingStroke?.surahNumber == _currentSurahNumber &&
                                    _currentDrawingStroke?.ayahNumber == ayat.ayat;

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
}
