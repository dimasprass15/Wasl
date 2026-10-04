import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../../teacher/widgets/share_class_modal.dart';

/// Header atas layar kelas (timer LIVE, badge jenis kelas, roster santri, tombol undang).
class TalaqqiTopHeader extends StatelessWidget {
  final bool isGuru;
  final String classType;
  final ValueNotifier<int> sessionSecondsNotifier;
  final String Function(int seconds) formatDuration;
  final VoidCallback showHalaqohRosterSheet;
  final int halaqohRosterLength;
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
    required this.formatDuration,
    required this.showHalaqohRosterSheet,
    required this.halaqohRosterLength,
    required this.isSpotlightedByTeacher,
    required this.effectiveOrgId,
    required this.orgName,
    required this.guruName,
    required this.effectiveClassType,
  });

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
                  // Dot LIVE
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

                  // Timer LIVE
                  ValueListenableBuilder<int>(
                    valueListenable: sessionSecondsNotifier,
                    builder: (context, seconds, _) {
                      return Text(
                        'LIVE ${formatDuration(seconds)}',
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
                  Container(width: 1, height: 12, color: Colors.white24),
                  const SizedBox(width: 8),

                  // Badge jenis kelas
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

                  // Badge/Button khusus Halaqoh
                  if (isHalaqoh) ...[
                    if (isGuru) ...[
                      // Tombol Roster Santri (hanya guru)
                      const SizedBox(width: 7),
                      InkWell(
                        onTap: showHalaqohRosterSheet,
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
                                '$halaqohRosterLength Santri',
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
                      // Badge "Giliran Anda" untuk santri yang di-spotlight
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

                  // Tombol Bagikan Link / Undang (guru only)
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
