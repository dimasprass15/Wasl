import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Banner indikator yang muncul di atas layar ketika Guru mengaktifkan mode coret.
/// Memiliki tombol cepat untuk mematikan mode coret dan kembali ke mode scroll.
class TalaqqiDrawingActiveBanner extends StatelessWidget {
  final VoidCallback onDeactivateDrawing;

  const TalaqqiDrawingActiveBanner({
    super.key,
    required this.onDeactivateDrawing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD97706).withValues(alpha: 0.5),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.edit_rounded, size: 14, color: Colors.black),
          const SizedBox(width: 6),
          Text(
            'Mode Coret Aktif',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.black,
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: onDeactivateDrawing,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.pan_tool_alt_rounded, size: 11, color: Colors.black),
                  const SizedBox(width: 3),
                  Text(
                    'Mode Scroll',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
