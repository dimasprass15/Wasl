import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../models/annotation_model.dart';

/// Floating Non-Intrusive Toolbar untuk Guru Talaqqi
/// Dimulai dalam bentuk collapsed bubble ramping agar tidak menutupi teks Quran,
/// dan mendukung beralih cepat antara Mode Scroll Baca & Mode Coret.
class AnnotationToolbar extends StatefulWidget {
  final AnnotationToolType activeTool;
  final Color activeColor;
  final TalaqqiCanvasMode? canvasMode;
  final bool canUndo;
  final bool isDrawingActive;
  final bool isStrokesVisible;
  final ValueChanged<AnnotationToolType> onToolChanged;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<TalaqqiCanvasMode>? onModeChanged;
  final VoidCallback onUndo;
  final VoidCallback onClearAll;
  final VoidCallback onToggleDrawing;
  final VoidCallback onToggleStrokesVisibility;

  const AnnotationToolbar({
    super.key,
    required this.activeTool,
    required this.activeColor,
    this.canvasMode,
    required this.canUndo,
    required this.isDrawingActive,
    this.isStrokesVisible = true,
    required this.onToolChanged,
    required this.onColorChanged,
    this.onModeChanged,
    required this.onUndo,
    required this.onClearAll,
    required this.onToggleDrawing,
    required this.onToggleStrokesVisibility,
  });

  @override
  State<AnnotationToolbar> createState() => _AnnotationToolbarState();
}

class _AnnotationToolbarState extends State<AnnotationToolbar> {
  // Default collapsed agar layar Quran 100% bersih dan tidak terhalang
  bool _isExpanded = false;
  bool _showColorPicker = false;

  final List<Color> _paletteColors = const [
    Color(0xFFF59E0B), // Emas / Kuning Tajwid
    Color(0xFFEF4444), // Merah Makhorijul Huruf
    Color(0xFF10B981), // Mint / Ikhfa & Dengung
    Color(0xFF38BDF8), // Cyan / Mad Wajib
    Color(0xFFFFFFFF), // Putih Bersih
  ];

  @override
  Widget build(BuildContext context) {
    if (!_isExpanded) {
      return _buildCollapsedFloatingButton();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: widget.isDrawingActive
                  ? AppColors.brandGold.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.18),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Row: Mode Interaksi (Scroll / Coret) + Alat Pena, Stabilo, Penghapus, Warna, Mata, Undo, Hapus, Tutup
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Tombol Saklar Utama: Mode Coret vs Mode Scroll/Baca
                  InkWell(
                    onTap: widget.onToggleDrawing,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: widget.isDrawingActive
                            ? AppColors.brandGold.withValues(alpha: 0.25)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: widget.isDrawingActive ? AppColors.brandGold : Colors.white24,
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            widget.isDrawingActive ? Icons.edit_rounded : Icons.pan_tool_alt_rounded,
                            size: 14,
                            color: widget.isDrawingActive ? AppColors.brandGold : AppColors.brandMint,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            widget.isDrawingActive ? 'Mode Coret' : 'Mode Scroll',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: widget.isDrawingActive ? AppColors.brandGold : Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Tool: Pena
                  _buildToolIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Pena',
                    isActive: widget.isDrawingActive && widget.activeTool == AnnotationToolType.pen,
                    activeColor: widget.activeColor,
                    onTap: () {
                      if (!widget.isDrawingActive) widget.onToggleDrawing();
                      widget.onToolChanged(AnnotationToolType.pen);
                    },
                  ),
                  const SizedBox(width: 5),

                  // Tool: Stabilo (Highlighter)
                  _buildToolIconButton(
                    icon: Icons.border_color_rounded,
                    tooltip: 'Stabilo Tajwid',
                    isActive: widget.isDrawingActive && widget.activeTool == AnnotationToolType.highlighter,
                    activeColor: AppColors.brandGold,
                    onTap: () {
                      if (!widget.isDrawingActive) widget.onToggleDrawing();
                      widget.onToolChanged(AnnotationToolType.highlighter);
                    },
                  ),
                  const SizedBox(width: 5),

                  // Tool: Laser Pointer (Sorot Huruf Presisi Real-Time)
                  _buildToolIconButton(
                    icon: Icons.flare_rounded,
                    tooltip: 'Laser Pointer (Sorot Huruf)',
                    isActive: widget.isDrawingActive && widget.activeTool == AnnotationToolType.laser,
                    activeColor: const Color(0xFFFF2D55),
                    onTap: () {
                      if (!widget.isDrawingActive) widget.onToggleDrawing();
                      widget.onToolChanged(AnnotationToolType.laser);
                    },
                  ),
                  const SizedBox(width: 5),

                  // Tool: Penghapus (Eraser)
                  _buildToolIconButton(
                    icon: Icons.auto_fix_normal_rounded,
                    tooltip: 'Penghapus',
                    isActive: widget.isDrawingActive && widget.activeTool == AnnotationToolType.eraser,
                    activeColor: Colors.pinkAccent,
                    onTap: () {
                      if (!widget.isDrawingActive) widget.onToggleDrawing();
                      widget.onToolChanged(AnnotationToolType.eraser);
                    },
                  ),
                  const SizedBox(width: 5),

                  // Color Picker Indicator
                  InkWell(
                    onTap: () => setState(() => _showColorPicker = !_showColorPicker),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _showColorPicker ? AppColors.brandGold : Colors.white24,
                          width: 1.2,
                        ),
                      ),
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: widget.activeColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: widget.activeColor.withValues(alpha: 0.6),
                              blurRadius: 5,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),

                  // Toggle Mata (Tampilkan / Sembunyikan Coretan)
                  _buildToolIconButton(
                    icon: widget.isStrokesVisible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                    tooltip: widget.isStrokesVisible ? 'Sembunyikan Coretan' : 'Tampilkan Coretan',
                    isActive: !widget.isStrokesVisible,
                    activeColor: Colors.amber,
                    onTap: widget.onToggleStrokesVisibility,
                  ),
                  const SizedBox(width: 5),

                  // Undo Button
                  _buildToolIconButton(
                    icon: Icons.undo_rounded,
                    tooltip: 'Batal Coretan',
                    isActive: false,
                    isDisabled: !widget.canUndo,
                    onTap: widget.canUndo ? widget.onUndo : null,
                  ),
                  const SizedBox(width: 5),

                  // Clear All (Trash)
                  _buildToolIconButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Hapus Semua',
                    isActive: false,
                    activeColor: Colors.redAccent,
                    onTap: _confirmClearAll,
                  ),
                  const SizedBox(width: 6),
                  Container(width: 1, height: 18, color: Colors.white24),
                  const SizedBox(width: 6),
                  // Tutup / Minimize ke bubble
                  InkWell(
                    onTap: () => setState(() {
                      _isExpanded = false;
                      _showColorPicker = false;
                    }),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),

              // Popout Color Picker Palette
              if (_showColorPicker) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: _paletteColors.map((color) {
                    final isSelected = widget.activeColor.toARGB32() == color.toARGB32();
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () {
                          widget.onColorChanged(color);
                          setState(() => _showColorPicker = false);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? Colors.white : Colors.white24,
                              width: isSelected ? 2.5 : 1.0,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: color.withValues(alpha: 0.7),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Collapsed Floating Action Button ramping (Non-Intrusive)
  Widget _buildCollapsedFloatingButton() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _isExpanded = true),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: widget.isDrawingActive
                      ? AppColors.brandGold
                      : Colors.white.withValues(alpha: 0.22),
                  width: 1.2,
                ),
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
                  Icon(
                    widget.isDrawingActive
                        ? (widget.activeTool == AnnotationToolType.laser
                            ? Icons.flare_rounded
                            : Icons.edit_rounded)
                        : Icons.border_color_rounded,
                    size: 16,
                    color: widget.isDrawingActive
                        ? (widget.activeTool == AnnotationToolType.laser
                            ? const Color(0xFFFF2D55)
                            : AppColors.brandGold)
                        : AppColors.brandMint,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.isDrawingActive
                        ? (widget.activeTool == AnnotationToolType.laser
                            ? 'Laser Pointer Aktif'
                            : 'Mode Coret Aktif')
                        : 'Anotasi & Coretan',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_less_rounded, size: 16, color: Colors.white60),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolIconButton({
    required IconData icon,
    required String tooltip,
    required bool isActive,
    Color activeColor = AppColors.brandGold,
    bool isDisabled = false,
    VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: isDisabled ? null : onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.all(6.5),
          decoration: BoxDecoration(
            color: isActive
                ? activeColor.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: isActive ? activeColor : Colors.white12,
              width: 1.0,
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: isDisabled
                ? Colors.white24
                : (isActive ? activeColor : Colors.white70),
          ),
        ),
      ),
    );
  }

  void _confirmClearAll() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Colors.white12),
        ),
        title: Text(
          'Hapus Semua Coretan?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        content: Text(
          'Seluruh coretan dan stabilo pada sesi ini akan dibersihkan dari layar Anda dan santri.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: Colors.white70,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Batal',
              style: GoogleFonts.plusJakartaSans(color: Colors.white60),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onClearAll();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              'Hapus',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
