import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:livekit_client/livekit_client.dart';
import '../../../core/theme/app_colors.dart';
import 'network_quality_indicator.dart';
import 'talaqqi_avatar_tile.dart';

/// Card untuk menampilkan video atau avatar dari peserta halaqoh/talaqqi.
class TalaqqiParticipantCard extends StatelessWidget {
  final bool isTeacher;
  final bool isCompact;
  final bool isSelf;
  final String name;
  final bool isMicActive;
  final bool isHandRaised;
  final String? statusText;
  final bool isReconnecting;
  final ConnectionQuality connectionQuality;
  final String? classType;
  final VideoTrack? videoTrack;
  final Widget? videoWidget;
  final Key? videoKey;
  final String? roleBadgeText;
  final String? avatarStatusText;

  const TalaqqiParticipantCard({
    super.key,
    required this.isTeacher,
    this.isCompact = false,
    required this.isSelf,
    required this.name,
    required this.isMicActive,
    this.isHandRaised = false,
    this.statusText,
    this.isReconnecting = false,
    required this.connectionQuality,
    this.classType = 'private',
    this.videoTrack,
    this.videoWidget,
    this.videoKey,
    this.roleBadgeText,
    this.avatarStatusText,
  });

  Widget _buildVideoTrackView(VideoTrack track) {
    Widget renderer = VideoTrackRenderer(
      track,
      key: videoKey,
      fit: VideoViewFit.contain,
    );

    if (isSelf) {
      renderer = Transform(
        alignment: Alignment.center,
        transform: Matrix4.rotationY(math.pi),
        child: renderer,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child: Container(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            color: const Color(0xFF070B14),
            child: Center(
              child: renderer,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = isTeacher ? AppColors.brandGold : AppColors.brandMint;

    return Container(
      key: ValueKey('card_${isTeacher ? "teacher" : "student"}'),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isMicActive
              ? borderColor.withValues(alpha: 0.85)
              : borderColor.withValues(alpha: 0.45),
          width: isMicActive ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isMicActive
                ? borderColor.withValues(alpha: 0.22)
                : Colors.black.withValues(alpha: 0.45),
            blurRadius: isMicActive ? 16 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18.5),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video / Camera / Avatar Background
            if (videoWidget != null)
              videoWidget!
            else if (videoTrack != null)
              _buildVideoTrackView(videoTrack!)
            else
              TalaqqiAvatarTile(
                isTeacher: isTeacher,
                name: name,
                isCompact: isCompact,
                statusText: avatarStatusText ?? statusText ?? '',
                isReconnecting: isReconnecting,
                connectionQuality: connectionQuality,
              ),

            // 2. Top Header Tag (Role Badge & Audio Status)
            Positioned(
              top: isCompact ? 6 : 10,
              left: isCompact ? 8 : 12,
              right: isCompact ? 8 : 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Role Badge
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 7 : 9,
                      vertical: isCompact ? 3 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: (isTeacher ? AppColors.brandGold : AppColors.brandMint)
                          .withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (isTeacher ? AppColors.brandGold : AppColors.brandMint)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isTeacher ? Icons.school_rounded : Icons.person_rounded,
                          size: isCompact ? 11 : 13,
                          color: isTeacher ? AppColors.brandGold : AppColors.brandMint,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          roleBadgeText ?? (isTeacher ? 'Ustadz' : (classType == 'halaqoh' ? 'Santri Tilawah' : 'Santri')),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: isCompact ? 9.5 : 11,
                            fontWeight: FontWeight.w800,
                            color: isTeacher ? AppColors.brandGold : AppColors.brandMint,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Mic Status Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isMicActive
                              ? Icons.mic_rounded
                              : Icons.mic_off_rounded,
                          size: isCompact ? 12 : 14,
                          color: isMicActive
                              ? AppColors.brandMint
                              : Colors.redAccent,
                        ),
                        if (!isCompact) ...[
                          const SizedBox(width: 4),
                          Text(
                            isMicActive ? 'Audio HD' : 'Mute',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 3. Hand Raised Overlay for Student
            if (isHandRaised)
              Positioned(
                top: isCompact ? 36 : 42,
                right: isCompact ? 8 : 12,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 7 : 10,
                    vertical: isCompact ? 3 : 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD97706).withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.front_hand_rounded,
                          size: isCompact ? 12 : 14, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(
                        'Minta Ulang',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: isCompact ? 10 : 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 4. Bottom Name Bar
            Positioned(
              bottom: isCompact ? 6 : 10,
              left: isCompact ? 8 : 12,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: isCompact ? 3 : 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.liveIndicator,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: isCompact ? 10.5 : 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    NetworkQualityIndicator(
                      quality: connectionQuality,
                      height: isCompact ? 9 : 11,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
