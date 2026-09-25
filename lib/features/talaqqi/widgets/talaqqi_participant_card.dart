import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:livekit_client/livekit_client.dart';
import '../../../core/theme/app_colors.dart';

class TalaqqiParticipantCard extends StatelessWidget {
  final bool isTeacher;
  final bool isCompact;
  final bool isSelf;
  final String name;
  final String roleBadgeText;
  final bool isMicActive;
  final VideoTrack? videoTrack;
  final GlobalKey? videoKey;
  final bool isHandRaised;
  final ConnectionQuality connectionQuality;
  final bool isReconnecting;
  final String avatarStatusText;

  const TalaqqiParticipantCard({
    super.key,
    required this.isTeacher,
    this.isCompact = false,
    required this.isSelf,
    required this.name,
    required this.roleBadgeText,
    required this.isMicActive,
    this.videoTrack,
    this.videoKey,
    required this.isHandRaised,
    required this.connectionQuality,
    required this.isReconnecting,
    required this.avatarStatusText,
  });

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
            // 1. Video / Camera / Avatar Background (LiveKit SFU Stream)
            if (videoTrack != null)
              _buildVideoTrackView(videoTrack!, isMirror: isSelf, isTeacher: isTeacher)
            else
              _buildAvatarTile(
                isTeacher: isTeacher,
                name: name,
                isCompact: isCompact,
                isReconnecting: isReconnecting,
                statusText: avatarStatusText,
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
                          roleBadgeText,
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
                    _buildNetworkQualityIndicator(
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

  Widget _buildVideoTrackView(VideoTrack track, {bool isMirror = false, required bool isTeacher}) {
    Widget videoWidget = VideoTrackRenderer(
      track,
      key: videoKey,
      fit: VideoViewFit.contain,
    );

    if (isMirror) {
      videoWidget = Transform(
        alignment: Alignment.center,
        transform: Matrix4.rotationY(math.pi),
        child: videoWidget,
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
              child: videoWidget,
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatarTile({
    required bool isTeacher,
    required String name,
    required bool isCompact,
    required bool isReconnecting,
    required String statusText,
  }) {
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
                  _buildNetworkQualityIndicator(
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
}
