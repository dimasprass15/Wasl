import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../../teacher/widgets/share_class_modal.dart';

class TalaqqiNetworkBanner extends StatelessWidget {
  final bool isLocalReconnecting;
  final bool isTeacherReconnecting;
  final bool isTeacherTemporaryAway;
  final int teacherDisconnectedSeconds;

  const TalaqqiNetworkBanner({
    super.key,
    required this.isLocalReconnecting,
    required this.isTeacherReconnecting,
    required this.isTeacherTemporaryAway,
    required this.teacherDisconnectedSeconds,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color bgColor;
    Color borderColor;
    String title;
    String? subtitle;

    if (isLocalReconnecting) {
      icon = Icons.wifi_off_rounded;
      bgColor = const Color(0xFFDC2626);
      borderColor = const Color(0xFFEF4444);
      title = 'Koneksi Internet Anda Terganggu';
      subtitle = 'Mencoba menghubungkan kembali ke ruang kelas...';
    } else if (isTeacherReconnecting) {
      icon = Icons.hourglass_top_rounded;
      bgColor = const Color(0xFFD97706);
      borderColor = const Color(0xFFF59E0B);
      title = 'Koneksi Ustadz Terputus ($teacherDisconnectedSeconds dtk)';
      subtitle = 'Menunggu Ustadz menyambung kembali. Anda dapat tetap membaca mushaf.';
    } else if (isTeacherTemporaryAway) {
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
}

class TalaqqiTopHeader extends StatelessWidget {
  final bool isGuru;
  final String classType;
  final ValueNotifier<int> sessionSecondsNotifier;
  final int halaqohRosterCount;
  final VoidCallback onShowHalaqohRoster;
  final bool isSpotlightedByTeacher;
  final String effectiveOrgId;
  final String orgName;
  final String guruName;
  final String effectiveClassType;

  const TalaqqiTopHeader({
    super.key,
    required this.isGuru,
    required this.classType,
    required this.sessionSecondsNotifier,
    required this.halaqohRosterCount,
    required this.onShowHalaqohRoster,
    required this.isSpotlightedByTeacher,
    required this.effectiveOrgId,
    required this.orgName,
    required this.guruName,
    required this.effectiveClassType,
  });

  String _formatDuration(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isHalaqoh = classType == 'halaqoh';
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
                    valueListenable: sessionSecondsNotifier,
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
                    if (isGuru) ...[
                      const SizedBox(width: 7),
                      InkWell(
                        onTap: onShowHalaqohRoster,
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
                                '$halaqohRosterCount Santri',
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
                    ] else if (isSpotlightedByTeacher) ...[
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
                  if (isGuru) ...[
                    const SizedBox(width: 7),
                    InkWell(
                      onTap: () {
                        ShareClassModal.show(
                          context,
                          orgId: effectiveOrgId,
                          orgName: orgName,
                          teacherName: guruName,
                          classType: effectiveClassType,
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
}
