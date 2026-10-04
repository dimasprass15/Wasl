import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:livekit_client/livekit_client.dart';
import '../../../core/theme/app_colors.dart';
import 'network_quality_indicator.dart';

/// Avatar pengganti kamera ketika dimatikan atau offline.
class TalaqqiAvatarTile extends StatelessWidget {
  final bool isTeacher;
  final String name;
  final bool isCompact;
  final String statusText;
  final ConnectionQuality connectionQuality;
  final bool isReconnecting;

  const TalaqqiAvatarTile({
    super.key,
    required this.isTeacher,
    required this.name,
    required this.isCompact,
    required this.statusText,
    required this.connectionQuality,
    this.isReconnecting = false,
  });

  @override
  Widget build(BuildContext context) {
    final avatarSize = isCompact ? 36.0 : 72.0;
    final primaryColor = isReconnecting
        ? const Color(0xFFF59E0B)
        : (isTeacher ? AppColors.brandGold : AppColors.brandMint);

    return Container(
      color: isReconnecting
          ? const Color(0xFF261806)
          : (isTeacher ? const Color(0xFF131F37) : const Color(0xFF0D252E)),
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 12, vertical: isCompact ? 4 : 8),
      child: Center(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      primaryColor,
                      primaryColor.withValues(alpha: 0.7),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.35),
                      blurRadius: isCompact ? 10 : 18,
                      spreadRadius: 1,
                    ),
                  ],
                  border: Border.all(
                    color: isReconnecting ? const Color(0xFFF59E0B) : Colors.white,
                    width: isReconnecting ? 2.5 : 2.0,
                  ),
                ),
                child: Center(
                  child: Icon(
                    isReconnecting
                        ? Icons.hourglass_top_rounded
                        : (isTeacher ? Icons.school_rounded : Icons.person_rounded),
                    size: avatarSize * 0.50,
                    color: Colors.white,
                  ),
                ),
              ),
              SizedBox(height: isCompact ? 4 : 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: isCompact ? 11 : 14.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  NetworkQualityIndicator(
                    quality: connectionQuality,
                    height: isCompact ? 10 : 13,
                  ),
                ],
              ),
              SizedBox(height: isCompact ? 1 : 3),
              Text(
                statusText,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: isCompact ? 9.5 : 11,
                  fontWeight: isReconnecting ? FontWeight.w800 : FontWeight.w600,
                  color: isReconnecting ? const Color(0xFFFBBF24) : primaryColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
