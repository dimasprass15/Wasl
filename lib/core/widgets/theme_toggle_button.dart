import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../theme/theme_controller.dart';

class ThemeToggleButton extends StatelessWidget {
  final bool isCompact;

  const ThemeToggleButton({super.key, this.isCompact = false});

  void _showThemeSelectorModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.border,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.borderDark : AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Pilih Tema Tampilan',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Sesuaikan tampilan antarmuka aplikasi Wasl sesuai kenyamanan Anda.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              _buildThemeOption(
                context,
                title: 'Otomatis Sesuai Waktu',
                subtitle: 'Siang (06:00-18:00) Terang • Malam (18:00-06:00) Gelap',
                icon: Icons.access_time_rounded,
                mode: AppThemeMode.autoTime,
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildThemeOption(
                context,
                title: 'Mode Terang (Light Mode)',
                subtitle: 'Tampilan bersih, cerah, dan kontras tinggi',
                icon: Icons.wb_sunny_rounded,
                mode: AppThemeMode.light,
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildThemeOption(
                context,
                title: 'Mode Gelap (Dark Mode)',
                subtitle: 'Tampilan gelap obsidian elegan, nyaman di mata',
                icon: Icons.nightlight_round,
                mode: AppThemeMode.dark,
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildThemeOption(
                context,
                title: 'Ikuti Pengaturan Sistem HP',
                subtitle: 'Menyesuaikan dengan preferensi perangkat Anda',
                icon: Icons.settings_brightness_rounded,
                mode: AppThemeMode.system,
                isDark: isDark,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThemeOption(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required AppThemeMode mode,
    required bool isDark,
  }) {
    final isSelected = ThemeController.currentAppThemeMode == mode;
    return InkWell(
      onTap: () {
        ThemeController.setThemeMode(mode);
        Navigator.pop(context);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                  ? AppColors.brandTeal.withValues(alpha: 0.15)
                  : AppColors.brandLightMint)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? (isDark ? AppColors.brandMint : AppColors.brandTeal)
                : (isDark ? AppColors.borderDark : AppColors.border),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected
                  ? (isDark ? AppColors.brandMint : AppColors.brandTeal)
                  : (isDark ? AppColors.textMutedDark : AppColors.textMuted),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle_rounded,
                size: 20,
                color: isDark ? AppColors.brandMint : AppColors.brandTeal,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode = ThemeController.currentAppThemeMode;

    IconData icon;
    if (currentMode == AppThemeMode.autoTime) {
      icon = Icons.access_time_filled_rounded;
    } else if (isDark) {
      icon = Icons.nightlight_round;
    } else {
      icon = Icons.wb_sunny_rounded;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showThemeSelectorModal(context),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: EdgeInsets.all(isCompact ? 6 : 8),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.surfaceElevatedDark
                : AppColors.brandLightMint,
            shape: BoxShape.circle,
            border: Border.all(
              color: isDark
                  ? AppColors.borderLightDark
                  : AppColors.brandMint.withValues(alpha: 0.4),
              width: 1.2,
            ),
          ),
          child: Icon(
            icon,
            size: isCompact ? 18 : 20,
            color: isDark ? AppColors.brandMint : AppColors.brandTeal,
          ),
        ),
      ),
    );
  }
}
