import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../models/annotation_model.dart';

/// Widget reusable untuk setiap tombol di call controls bar.
class UniformControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final Color activeColor;
  final LinearGradient? activeGradient;
  final VoidCallback onTap;
  final double? height;

  const UniformControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.activeColor,
    this.activeGradient,
    required this.onTap,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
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
            color: isActive ? null : Colors.white.withValues(alpha: 0.06),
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

/// Bar kontrol kelas (mic, kamera, alat ajar, speaker, end call).
/// Dipisahkan dari layar utama agar file utama lebih ramping.
class TalaqqiCallControls extends StatelessWidget {
  final bool isGuru;
  final String classType;
  final bool isMicOn;
  final VoidCallback toggleMic;
  final bool isCameraLoading;
  final bool isCameraOn;
  final VoidCallback toggleCamera;
  final bool isSpotlightedByTeacher;
  final bool isMushafOpen;
  final TalaqqiCanvasMode canvasMode;
  final int sessionPdfsLength;
  final VoidCallback showTeachingToolsSheet;
  final bool isHandRaised;
  final VoidCallback toggleHandRaise;
  final bool isSpeakerOn;
  final VoidCallback toggleSpeaker;
  final VoidCallback confirmEndCall;

  const TalaqqiCallControls({
    super.key,
    required this.isGuru,
    required this.classType,
    required this.isMicOn,
    required this.toggleMic,
    required this.isCameraLoading,
    required this.isCameraOn,
    required this.toggleCamera,
    required this.isSpotlightedByTeacher,
    required this.isMushafOpen,
    required this.canvasMode,
    required this.sessionPdfsLength,
    required this.showTeachingToolsSheet,
    required this.isHandRaised,
    required this.toggleHandRaise,
    required this.isSpeakerOn,
    required this.toggleSpeaker,
    required this.confirmEndCall,
  });

  @override
  Widget build(BuildContext context) {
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
                child: UniformControlButton(
                  icon: isMicOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                  label: isMicOn ? 'Mic On' : 'Mute',
                  isActive: isMicOn,
                  activeColor: AppColors.brandMint,
                  activeGradient: const LinearGradient(
                    colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  onTap: toggleMic,
                ),
              ),
              const SizedBox(width: 5),

              // 2. Tombol Kamera (On / Off)
              if (isGuru || classType != 'halaqoh' || isSpotlightedByTeacher) ...[
                Expanded(
                  child: UniformControlButton(
                    icon: isCameraLoading
                        ? Icons.hourglass_top_rounded
                        : (isCameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded),
                    label: isCameraLoading
                        ? 'Buka...'
                        : (isCameraOn ? 'Kamera' : 'Cam Off'),
                    isActive: isCameraOn,
                    activeColor: AppColors.brandTeal,
                    activeGradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF38BDF8)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    onTap: toggleCamera,
                  ),
                ),
                const SizedBox(width: 5),
              ],

              // 3. Tombol Tengah:
              //    - Untuk Guru: Selector Alat Ajar (Mushaf / Papan Tulis / Kitab PDF)
              //    - Untuk Santri: Angkat Tangan / Tanya Ulang
              if (isGuru) ...[
                Expanded(
                  child: UniformControlButton(
                    icon: isMushafOpen
                        ? (canvasMode == TalaqqiCanvasMode.pdf
                            ? Icons.picture_as_pdf_rounded
                            : (canvasMode == TalaqqiCanvasMode.whiteboard
                                ? Icons.draw_rounded
                                : Icons.menu_book_rounded))
                        : Icons.auto_stories_rounded,
                    label: isMushafOpen
                        ? (canvasMode == TalaqqiCanvasMode.pdf
                            ? (sessionPdfsLength > 1 ? 'Kitab ($sessionPdfsLength)' : 'Kitab')
                            : (canvasMode == TalaqqiCanvasMode.whiteboard
                                ? 'Papan'
                                : 'Mushaf'))
                        : 'Alat Ajar',
                    isActive: isMushafOpen,
                    activeColor: canvasMode == TalaqqiCanvasMode.pdf
                        ? const Color(0xFF38BDF8)
                        : (canvasMode == TalaqqiCanvasMode.whiteboard
                            ? AppColors.brandTeal
                            : AppColors.brandGold),
                    activeGradient: isMushafOpen
                        ? (canvasMode == TalaqqiCanvasMode.pdf
                            ? const LinearGradient(
                                colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              )
                            : (canvasMode == TalaqqiCanvasMode.whiteboard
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
                    onTap: showTeachingToolsSheet,
                  ),
                ),
              ] else ...[
                Expanded(
                  child: UniformControlButton(
                    icon: Icons.front_hand_rounded,
                    label: isHandRaised ? 'Turunkan' : 'Tanya/Ulang',
                    isActive: isHandRaised,
                    activeColor: AppColors.brandGold,
                    activeGradient: const LinearGradient(
                      colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    onTap: toggleHandRaise,
                  ),
                ),
              ],
              const SizedBox(width: 5),

              // 4. Tombol Speaker / Headset
              Expanded(
                child: UniformControlButton(
                  icon: isSpeakerOn ? Icons.volume_up_rounded : Icons.headphones_rounded,
                  label: isSpeakerOn ? 'Speaker' : 'Headset',
                  isActive: true,
                  activeColor: isSpeakerOn ? AppColors.brandGold : AppColors.brandMint,
                  activeGradient: isSpeakerOn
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
                  onTap: toggleSpeaker,
                ),
              ),
              const SizedBox(width: 6),
              Container(width: 1, height: 24, color: Colors.white24),
              const SizedBox(width: 6),

              // 4b. Tombol PiP (Picture in Picture) — disabled
              Expanded(
                child: UniformControlButton(
                  icon: Icons.picture_in_picture_alt_rounded,
                  label: 'Mengambang',
                  isActive: true,
                  activeColor: AppColors.brandGold,
                  activeGradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  onTap: () {}, // PiP disabled
                ),
              ),
              const SizedBox(width: 6),

              // 5. Tombol Akhiri / Keluar Kelas (Merah)
              Expanded(
                child: UniformControlButton(
                  icon: Icons.call_end_rounded,
                  label: isGuru ? 'Selesai' : 'Keluar',
                  isActive: true,
                  activeColor: const Color(0xFFE11D48),
                  activeGradient: const LinearGradient(
                    colors: [Color(0xFFE11D48), Color(0xFFBE123C)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  onTap: confirmEndCall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
