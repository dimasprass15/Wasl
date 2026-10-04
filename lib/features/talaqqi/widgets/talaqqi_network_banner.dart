import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Banner status koneksi jaringan untuk layar Talaqqi.
/// Ditampilkan di atas layar saat koneksi terganggu.
class TalaqqiNetworkBanner extends StatelessWidget {
  final bool isLocalReconnecting;
  final bool isTeacherReconnecting;
  final int teacherDisconnectedSeconds;
  final bool isTeacherTemporaryAway;

  const TalaqqiNetworkBanner({
    super.key,
    required this.isLocalReconnecting,
    required this.isTeacherReconnecting,
    required this.teacherDisconnectedSeconds,
    required this.isTeacherTemporaryAway,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color bgColor;
    Color borderColor;
    String title;
    String subtitle;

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
      subtitle = "Sesi kelas tetap aktif. Anda dapat melanjutkan membaca / muraja'ah.";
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
