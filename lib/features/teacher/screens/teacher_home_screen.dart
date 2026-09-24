import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/theme_toggle_button.dart';
import '../../auth/screens/activation_screen.dart';
import '../../talaqqi/screens/private_talaqqi_screen.dart';
import '../widgets/share_class_modal.dart';

class TeacherHomeScreen extends StatefulWidget {
  final String? initialDisplayName;
  final String? initialOrgName;

  const TeacherHomeScreen({
    super.key,
    this.initialDisplayName,
    this.initialOrgName,
  });

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen> {
  String _displayName = 'Ustadz';
  String _orgName = 'Lembaga Wasl';
  String _packageType = 'personal';
  String _orgId = '';
  bool _isLoading = true;

  // State untuk Pilihan Kelas & Deteksi Sesi Aktif
  String _selectedClassType = 'private'; // Default privat (1-on-1)
  bool _isSessionLive = false;
  String _activeSessionClassType = 'private';
  bool _isSessionManuallyEnded = false; // Guard: cegah event stale menimpa state setelah sesi diakhiri
  StreamSubscription<Map<String, dynamic>>? _sessionSub;

  @override
  void initState() {
    super.initState();
    _loadSessionAndOrgData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateService.showUpdateDialogIfNeeded(context);
      }
    });
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    super.dispose();
  }

  Future<void> _loadSessionAndOrgData() async {
    final session = await SupabaseService.getLocalUserSession();
    final orgData = await SupabaseService.fetchOrganizationDetails();

    if (mounted) {
      setState(() {
        _displayName = session['displayName'] ?? widget.initialDisplayName ?? 'Ustadz';
        _orgName = orgData['name'] ?? session['orgName'] ?? widget.initialOrgName ?? 'Lembaga Wasl';
        _packageType = orgData['package_type'] ?? session['packageType'] ?? 'personal';
        _orgId = session['orgId'] ?? orgData['id'] ?? '';
        _isLoading = false;
      });
      _checkActiveSession();
      _initSessionSubscription();
    }
  }

  Future<void> _checkActiveSession() async {
    if (_orgId.isEmpty) return;
    try {
      final active = await SupabaseService.fetchActiveSession(_orgId);
      if (active != null && mounted) {
        final isLive = active['is_live'] == true;
        final classType = active['class_type'] ?? 'private';
        setState(() {
          _isSessionLive = isLive;
          _activeSessionClassType = classType;
          if (isLive) {
            _selectedClassType = classType;
          }
        });
      } else if (mounted) {
        setState(() {
          _isSessionLive = false;
        });
      }
    } catch (_) {}
  }

  void _initSessionSubscription() {
    if (_orgId.isEmpty) return;
    _sessionSub?.cancel();
    _sessionSub = SupabaseService.subscribeToTalaqqiSession(
      orgId: _orgId,
      onSessionUpdate: (data) {
        if (mounted) {
          // Abaikan update jika guru baru saja mengakhiri sesi secara manual
          // untuk mencegah event lama/tertunda menampilkan banner sesi aktif kembali
          if (_isSessionManuallyEnded && data['is_live'] == true) return;
          final isLive = data['is_live'] == true;
          final classType = data['class_type'] ?? 'private';
          setState(() {
            _isSessionLive = isLive;
            _activeSessionClassType = classType;
            if (isLive) {
              _selectedClassType = classType;
            }
          });
        }
      },
    );
  }

  String _formatPackageLabel(String pkg) {
    switch (pkg) {
      case 'personal':
      case 'trial_3_days':
        return 'Personal (Ustadz Mandiri)';
      case 'lembaga_5':
        return 'Lembaga Kecil (5 Guru)';
      case 'lembaga_10':
        return 'Lembaga Kecil (10 Guru)';
      case 'lembaga_besar':
        return 'Lembaga Besar (Dedicated VPS)';
      case 'yayasan_lkp':
        return 'Yayasan / LKP Enterprise';
      default:
        return 'Lisensi Terverifikasi';
    }
  }

  void _showLiveKitStatusModal() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            MediaQuery.of(context).viewInsets.bottom + 32,
          ),
          child: ResponsiveContentContainer(
            maxContentWidth: 600,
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
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.brandLightMint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.brandMint.withValues(alpha: 0.3),
                        ),
                      ),
                      child: const Icon(
                        Icons.sensors_rounded,
                        color: AppColors.brandTeal,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Status Koneksi Talaqqi',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AppColors.textPrimaryDark : AppColors.brandDarkNavy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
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
                                'Terkoneksi & Siap Sesi Talaqqi',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Divider(color: isDark ? AppColors.borderDark : AppColors.border, height: 1),
                const SizedBox(height: 16),
                _buildModalInfoTile(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Audio Jernih Khusus Al-Qur\'an',
                  subtitle: 'Opus 48kHz stereo codec untuk kejelasan makhraj huruf & tajwid.',
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildModalInfoTile(
                  icon: Icons.speed_rounded,
                  title: 'Ultra Low-Latency Wasl Direct',
                  subtitle: 'Transmisi audio real-time sub-150ms tanpa delay yang mengganggu.',
                  isDark: isDark,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandOceanic,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Tutup',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModalInfoTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceElevatedDark : AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? AppColors.borderDark : AppColors.borderLight),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.brandTeal),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _handleLogout() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.logout_rounded, color: AppColors.danger, size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Keluar Sesi Guru?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
              ),
            ),
          ],
        ),
        content: Text(
          'Kredensial aktivasi guru pada perangkat ini akan di-reset. Anda perlu memasukkan kode aktivasi kembali untuk masuk.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              'Batal',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.textMutedDark : AppColors.textMuted,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await SupabaseService.clearSession();
              if (!mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const ActivationScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text(
              'Ya, Keluar',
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

  void _showBlockedModeSwitchDialog(String activeMode, String targetMode) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFD97706).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_clock_rounded, color: Color(0xFFD97706), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Sesi $activeMode Masih Berjalan',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Sesi kelas $activeMode Anda saat ini masih aktif dan belum ditutup. Anda tidak dapat berpindah ke mode $targetMode sebelum menyelesaikan sesi kelas $activeMode terlebih dahulu.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(
              'Tutup',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.textMutedDark : AppColors.textMuted,
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(dialogCtx);
              _toggleLiveSession();
            },
            icon: const Icon(Icons.login_rounded, size: 16, color: Colors.white),
            label: Text(
              'Masuk Sesi $activeMode',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontSize: 12.5,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD97706),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleLiveSession() {
    final targetClassType = _isSessionLive ? _activeSessionClassType : _selectedClassType;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PrivateTalaqqiScreen(
          guruName: _displayName,
          orgName: _orgName,
          orgId: _orgId,
          isGuru: true,
          classType: targetClassType,
        ),
      ),
    ).then((endedSession) {
      if (mounted) {
        if (endedSession == true) {
          // Guru mengakhiri sesi: langsung reset state lokal tanpa menunggu DB sync
          // agar banner "sesi sedang berlangsung" tidak muncul setelah kembali.
          _isSessionManuallyEnded = true;
          SupabaseService.clearSessionCache(_orgId);
          setState(() {
            _isSessionLive = false;
            _activeSessionClassType = _selectedClassType;
          });
          // Refresh dari DB setelah sedikit delay agar DB commit selesai lebih dulu
          Future.delayed(const Duration(milliseconds: 1500), () {
            if (mounted) {
              _isSessionManuallyEnded = false;
              _checkActiveSession();
            }
          });
        } else {
          // Keluar sementara: cek DB untuk mendapatkan state terkini
          _checkActiveSession();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final logoSize = context.responsiveValue<double>(
      mobile: 62,
      tablet: 72,
      desktop: 78,
    );

    if (_isLoading) {
      return Scaffold(
        backgroundColor: isDark ? AppColors.backgroundDark : AppColors.background,
        body: const Center(child: CircularProgressIndicator(color: AppColors.brandMint)),
      );
    }

    final effectiveClassType = _isSessionLive ? _activeSessionClassType : _selectedClassType;
    final maxSantri = effectiveClassType == 'halaqoh' ? 10 : 1;

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(88),
        child: AppBar(
          backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          toolbarHeight: 88,
          title: ResponsiveContentContainer(
            maxContentWidth: 1000,
            child: Row(
              children: [
                // Identical Brand Logo (Wasl)
                SizedBox(
                  width: logoSize,
                  height: logoSize,
                  child: Image.asset(
                    'assets/logo.png',
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.school_outlined,
                      color: AppColors.brandTeal,
                      size: 44,
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // 3-Tier Brand Typography
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WASL',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.brandDarkNavy,
                        letterSpacing: 2.0,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Seamless Quran Connection',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                        letterSpacing: 0.1,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'by Tahseena',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? AppColors.textMutedDark : AppColors.textMuted,
                        letterSpacing: 0.4,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            // Theme Toggle Button
            const ThemeToggleButton(),
            const SizedBox(width: 6),

            // Exclamation Status Button (!)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _showLiveKitStatusModal,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceElevatedDark : AppColors.brandLightMint,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? AppColors.borderLightDark : AppColors.brandMint.withValues(alpha: 0.4),
                      width: 1.2,
                    ),
                  ),
                  child: Icon(
                    Icons.priority_high_rounded,
                    size: 19,
                    color: isDark ? AppColors.brandMint : AppColors.brandOceanic,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),

            // Logout Button
            IconButton(
              onPressed: _handleLogout,
              tooltip: 'Keluar Sesi Guru',
              style: IconButton.styleFrom(
                backgroundColor: isDark ? AppColors.surfaceElevatedDark : AppColors.surface,
                side: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.border,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.logout_rounded, color: AppColors.danger, size: 19),
            ),
            const SizedBox(width: 14),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: ResponsiveContentContainer(
            maxContentWidth: 1000,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // ================================================================
              // KETERANGAN LEMBAGA & PROFILE GURU (DI BAWAH HEADER)
              // ================================================================
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Icon Emblem Lembaga
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.brandGold.withValues(alpha: isDark ? 0.2 : 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.brandGold.withValues(alpha: 0.3),
                        ),
                      ),
                      child: const Icon(
                        Icons.mosque_rounded,
                        color: AppColors.brandGold,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Detail Lembaga dari Database
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _orgName,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Online Green Status Dot
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppColors.liveIndicator,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _formatPackageLabel(_packageType),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.brandTeal,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Pengampu: $_displayName',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: isDark ? AppColors.textMutedDark : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // ================================================================
              // 2. HERO CARD: LIVE TALAQQI CONTROLLER (COMMAND CENTER)
              // ================================================================
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: isDark
                      ? const LinearGradient(
                          colors: [Color(0xFF131D31), Color(0xFF0F1728)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : const LinearGradient(
                          colors: [Color(0xFF1E3A52), Color(0xFF2C5364)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: isDark ? Colors.black.withValues(alpha: 0.4) : AppColors.brandDarkNavy.withValues(alpha: 0.25),
                      offset: const Offset(0, 8),
                      blurRadius: 24,
                    ),
                  ],
                  border: Border.all(
                    color: isDark ? AppColors.borderLightDark : Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Bar Card
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.brandMint.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.sensors_rounded,
                                color: AppColors.brandMint,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'RUANG TALAQQI',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),

                        // Kuota Label
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                          ),
                          child: Text(
                            'Kapasitas: $maxSantri Santri',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Banner Sesi Aktif Berlangsung (Jika Ada)
                    if (_isSessionLive) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD97706).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFF59E0B), width: 1.2),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded, color: Color(0xFFF59E0B), size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Sesi ${_activeSessionClassType == 'halaqoh' ? 'Halaqoh' : 'Privat'} sedang berlangsung. Pilihan mode dikunci agar santri yang sudah hadir tidak terputus.',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Selector Tipe Kelas: Halaqoh (Maks 10) vs Privat (Maks 1)
                    Text(
                      'Pilih Tipe Kelas Talaqqi:',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              if (_isSessionLive && _activeSessionClassType != 'halaqoh') {
                                _showBlockedModeSwitchDialog('Privat', 'Halaqoh');
                                return;
                              }
                              setState(() => _selectedClassType = 'halaqoh');
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                              decoration: BoxDecoration(
                                color: effectiveClassType == 'halaqoh'
                                    ? AppColors.brandMint.withValues(alpha: 0.25)
                                    : Colors.white.withValues(alpha: 0.05),
                                border: Border.all(
                                  color: effectiveClassType == 'halaqoh'
                                      ? AppColors.brandMint
                                      : Colors.white.withValues(alpha: 0.1),
                                  width: 1.5,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (_isSessionLive && _activeSessionClassType != 'halaqoh')
                                    const Padding(
                                      padding: EdgeInsets.only(right: 6),
                                      child: Icon(Icons.lock_rounded, color: Colors.white60, size: 15),
                                    )
                                  else
                                    const Icon(Icons.groups_rounded, color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Halaqoh (Maks 10)',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: (_isSessionLive && _activeSessionClassType != 'halaqoh')
                                          ? Colors.white60
                                          : Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              if (_isSessionLive && _activeSessionClassType != 'private') {
                                _showBlockedModeSwitchDialog('Halaqoh', 'Privat');
                                return;
                              }
                              setState(() => _selectedClassType = 'private');
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                              decoration: BoxDecoration(
                                color: effectiveClassType == 'private'
                                    ? AppColors.brandGold.withValues(alpha: 0.25)
                                    : Colors.white.withValues(alpha: 0.05),
                                border: Border.all(
                                  color: effectiveClassType == 'private'
                                      ? AppColors.brandGold
                                      : Colors.white.withValues(alpha: 0.1),
                                  width: 1.5,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (_isSessionLive && _activeSessionClassType != 'private')
                                    const Padding(
                                      padding: EdgeInsets.only(right: 6),
                                      child: Icon(Icons.lock_rounded, color: Colors.white60, size: 15),
                                    )
                                  else
                                    const Icon(Icons.person_rounded, color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Private (Maks 1)',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: (_isSessionLive && _activeSessionClassType != 'private')
                                          ? Colors.white60
                                          : Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Main Action Buttons Row: Mulai/Masuk Sesi + Bagikan Link
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: ElevatedButton(
                            onPressed: _toggleLiveSession,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isSessionLive ? AppColors.brandGold : AppColors.brandMint,
                              foregroundColor: AppColors.brandDarkNavy,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _isSessionLive ? Icons.login_rounded : Icons.play_arrow_rounded,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _isSessionLive
                                        ? 'Masuk Sesi'
                                        : 'Mulai Sesi Talaqqi',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              ShareClassModal.show(
                                context,
                                orgId: _orgId,
                                orgName: _orgName,
                                teacherName: _displayName,
                                classType: effectiveClassType,
                              );
                            },
                            icon: const Icon(Icons.share_rounded, size: 17, color: Colors.white),
                            label: Text(
                              'Bagikan Link',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.25),
                                width: 1.2,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    ),
  );
  }
}
