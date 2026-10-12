part of 'halaqoh_talaqqi_screen.dart';

extension _HalaqohTalaqqiScreenNavbar on _HalaqohTalaqqiScreenState {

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
                                '$_effectiveHalaqohParticipantCount Santri',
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
  // LIVEKIT VIDEO TRACK RENDERER (FULL SFU STREAM TATAP MUKA LIVE)
  // ============================================================================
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

              // 4b. Tombol Bisukan Semua — KHUSUS GURU HALAQOH
              if (widget.isGuru && widget.classType == 'halaqoh') ...[
                Expanded(
                  child: _isMuteAllLoading
                      ? Container(
                          height: MediaQuery.of(context).orientation == Orientation.landscape &&
                                  MediaQuery.of(context).size.height < 560
                              ? 42.0
                              : 48.0,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white24, width: 1.1),
                          ),
                          child: const Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white54,
                              ),
                            ),
                          ),
                        )
                      : _buildUniformControlButton(
                          icon: _isAllMuted
                              ? Icons.mic_rounded
                              : Icons.voice_over_off_rounded,
                          label: _isAllMuted ? 'Buka Mic' : 'Bisu Semua',
                          isActive: _isAllMuted,
                          activeColor: const Color(0xFFDC2626),
                          activeGradient: const LinearGradient(
                            colors: [Color(0xFFDC2626), Color(0xFFBE123C)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          onTap: _muteAllSantri,
                        ),
                ),
                const SizedBox(width: 5),
              ],

              // 4c. Tombol PiP (Picture in Picture)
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
