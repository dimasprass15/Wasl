import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../models/annotation_model.dart';
import 'tool_option_card.dart';

/// Menampilkan Modal Bottom Sheet untuk Pemilihan Media Belajar Guru (Mushaf, Whiteboard, Kitab PDF)
void showTalaqqiTeachingToolsSheet({
  required BuildContext context,
  required bool isMushafOpen,
  required TalaqqiCanvasMode canvasMode,
  required String currentSurahName,
  required int pdfCount,
  required String? activePdfName,
  required VoidCallback onOpenMushaf,
  required VoidCallback onOpenWhiteboard,
  required VoidCallback onOpenPdf,
  required VoidCallback onCloseMedia,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF0F172A),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.auto_stories_rounded, color: AppColors.brandGold, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    'Pilih Media & Alat Belajar',
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 1. Mushaf Al-Qur'an
              ToolOptionCard(
                title: 'Mushaf Al-Qur\'an',
                subtitle: isMushafOpen && canvasMode == TalaqqiCanvasMode.mushaf
                    ? 'Sedang Aktif (Surah $currentSurahName)'
                    : 'Buka Surah & Ayat untuk tilawah bersama',
                icon: Icons.menu_book_rounded,
                iconColor: AppColors.brandGold,
                isActive: isMushafOpen && canvasMode == TalaqqiCanvasMode.mushaf,
                onTap: () {
                  Navigator.pop(ctx);
                  onOpenMushaf();
                },
              ),
              const SizedBox(height: 8),

              // 2. Papan Tulis Digital
              ToolOptionCard(
                title: 'Papan Tulis Digital',
                subtitle: isMushafOpen && canvasMode == TalaqqiCanvasMode.whiteboard
                    ? 'Sedang Aktif (Kanvas Kosong)'
                    : 'Coret & jelaskan kaidah tajwid / catatan bebas',
                icon: Icons.draw_rounded,
                iconColor: AppColors.brandTeal,
                isActive: isMushafOpen && canvasMode == TalaqqiCanvasMode.whiteboard,
                onTap: () {
                  Navigator.pop(ctx);
                  onOpenWhiteboard();
                },
              ),
              const SizedBox(height: 8),

              // 3. Kitab PDF
              ToolOptionCard(
                title: pdfCount > 0
                    ? (pdfCount > 1 ? 'Kitab PDF ($pdfCount File)' : 'Kitab PDF')
                    : 'Kitab PDF (Belum Diunggah)',
                subtitle: isMushafOpen && canvasMode == TalaqqiCanvasMode.pdf
                    ? 'Sedang Aktif (${activePdfName ?? "Dokumen"})'
                    : (pdfCount > 0
                        ? 'Buka modul / kitab yang telah diunggah'
                        : 'Unggah file PDF saat membuat kelas'),
                icon: Icons.picture_as_pdf_rounded,
                iconColor: const Color(0xFF38BDF8),
                isActive: isMushafOpen && canvasMode == TalaqqiCanvasMode.pdf,
                isDisabled: pdfCount == 0,
                onTap: () {
                  Navigator.pop(ctx);
                  if (pdfCount > 0) {
                    onOpenPdf();
                  }
                },
              ),
              const SizedBox(height: 8),

              // 4. Tutup Media / Mode Tatap Muka Penuh
              if (isMushafOpen) ...[
                ToolOptionCard(
                  title: 'Tutup Media Belajar',
                  subtitle: 'Kembali ke mode tatap muka kamera penuh',
                  icon: Icons.fullscreen_rounded,
                  iconColor: const Color(0xFFF43F5E),
                  isActive: false,
                  isDestructive: true,
                  onTap: () {
                    Navigator.pop(ctx);
                    onCloseMedia();
                  },
                ),
                const SizedBox(height: 6),
              ],
            ],
          ),
        ),
      );
    },
  );
}
