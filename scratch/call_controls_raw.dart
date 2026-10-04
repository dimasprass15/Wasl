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
                  onTap: () => null /* Pip disabled */,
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
