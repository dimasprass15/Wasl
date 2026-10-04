import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:livekit_client/livekit_client.dart';

/// Widget indikator kualitas jaringan (bar sinyal 3-bar).
class NetworkQualityIndicator extends StatelessWidget {
  final ConnectionQuality quality;
  final double height;
  final bool showLabel;

  const NetworkQualityIndicator({
    super.key,
    required this.quality,
    this.height = 12.0,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context) {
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

    if (!showLabel) return barsWidget;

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
