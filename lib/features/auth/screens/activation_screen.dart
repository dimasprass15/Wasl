import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/deep_link_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/theme_toggle_button.dart';
import '../../student/screens/student_home_screen.dart';
import '../../teacher/screens/teacher_home_screen.dart';
import '../../talaqqi/screens/private_talaqqi_screen.dart';
import '../../talaqqi/screens/halaqoh_talaqqi_screen.dart';

class ActivationScreen extends StatefulWidget {
  final String? pendingOrgId;
  final String? pendingClassType;

  const ActivationScreen({
    super.key,
    this.pendingOrgId,
    this.pendingClassType,
  });

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateService.showUpdateDialogIfNeeded(context);
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _handleActivation() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final code = _codeController.text.trim().toUpperCase();
    final name = _nameController.text.trim();

    Map<String, dynamic> result;
    if (code.startsWith('GURU-') || code.contains('UST') || code.contains('TEACHER')) {
      result = await SupabaseService.activateTeacher(
        teacherCode: code,
        displayName: name,
      );
    } else if (code.startsWith('SANTRI-') || code.contains('STUDENT')) {
      result = await SupabaseService.registerStudent(
        studentCode: code,
        displayName: name,
      );
    } else {
      // Auto-detect code against Supabase database
      result = await SupabaseService.activateTeacher(
        teacherCode: code,
        displayName: name,
      );
      if (result['success'] != true) {
        final studentResult = await SupabaseService.registerStudent(
          studentCode: code,
          displayName: name,
        );
        if (studentResult['success'] == true) {
          result = studentResult;
        }
      }
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result['success'] == true) {
      final isTeacher = result['role'] == 'ustadz';
      final orgName = result['org_name'] ?? 'Lembaga Wasl';
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final pendingClass = await DeepLinkService.getAndClearPendingClassJoin();

      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isTeacher
                        ? AppColors.brandGold.withValues(alpha: 0.18)
                        : AppColors.brandMint.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isTeacher ? Icons.workspace_premium_rounded : Icons.check_circle_rounded,
                    color: isTeacher ? AppColors.brandGold : AppColors.brandTeal,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isTeacher ? 'Aktivasi Guru Berhasil!' : 'Aktivasi Santri Berhasil!',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.brandDarkNavy,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ahlan wa Sahlan, $name!',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  pendingClass != null
                      ? 'Akun Anda telah berhasil diaktivasi! Anda dapat langsung masuk ke ruang sesi kelas Talaqqi sekarang.'
                      : (isTeacher
                          ? 'Perangkat HP Anda telah berhasil terikat secara resmi dengan lisensi $orgName. Anda sekarang dapat membuka kelas Talaqqi.'
                          : 'Akun santri Anda telah aktif terdaftar di $orgName. Anda dapat langsung bergabung ke ruang Talaqqi Ustadz.'),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context); // Close dialog
                    if (pendingClass != null) {
                      final pClassType = pendingClass['classType'] ?? 'halaqoh';
                      final isHalaqoh = pClassType.toString().toLowerCase() == 'halaqoh';
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (context) => isHalaqoh
                              ? HalaqohTalaqqiScreen(
                                  guruName: isTeacher ? name : (pendingClass['teacherName']?.isNotEmpty == true ? pendingClass['teacherName']! : 'Ustadz Pengampu'),
                                  orgName: pendingClass['orgName']?.isNotEmpty == true ? pendingClass['orgName']! : orgName,
                                  santriName: isTeacher ? '' : name,
                                  orgId: pendingClass['orgId'],
                                  isGuru: isTeacher,
                                  classType: pClassType,
                                )
                              : PrivateTalaqqiScreen(
                                  guruName: isTeacher ? name : (pendingClass['teacherName']?.isNotEmpty == true ? pendingClass['teacherName']! : 'Ustadz Pengampu'),
                                  orgName: pendingClass['orgName']?.isNotEmpty == true ? pendingClass['orgName']! : orgName,
                                  santriName: isTeacher ? '' : name,
                                  orgId: pendingClass['orgId'],
                                  isGuru: isTeacher,
                                  classType: pClassType,
                                ),
                        ),
                      );
                    } else {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (context) => isTeacher
                              ? TeacherHomeScreen(
                                  initialDisplayName: name,
                                  initialOrgName: orgName,
                                )
                              : StudentHomeScreen(
                                  initialDisplayName: name,
                                  initialOrgName: orgName,
                                ),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isTeacher ? AppColors.brandDarkNavy : AppColors.brandTeal,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    pendingClass != null ? 'Langsung Masuk ke Kelas Talaqqi' : 'Masuk ke Halaman Utama',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    } else {
      // Tampilkan Pesan Error jika kode salah atau gagal
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  result['message'] ?? 'Kode aktivasi tidak valid atau tidak terdaftar.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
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
                            'Status Jaringan Wasl Cloud',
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
                                'Online & Siap Sesi Talaqqi',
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
                  title: 'Quran High-Fidelity Audio',
                  subtitle:
                      'Opus 48kHz stereo codec optimized for Tajweed resonance.',
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildModalInfoTile(
                  icon: Icons.speed_rounded,
                  title: 'Ultra Low-Latency Wasl Direct',
                  subtitle:
                      'Sub-150ms real-time audio/video transmission for interactive talaqqi.',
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final horizontalPadding = context.responsiveValue<double>(
      mobile: 16,
      tablet: 24,
      desktop: 32,
    );

    final logoSize = context.responsiveValue<double>(
      mobile: 62,
      tablet: 72,
      desktop: 78,
    );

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
                // Enlarged Wasl Logo (Clean & Transparent)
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
            // Theme Toggle Button (Light/Dark/Auto)
            const ThemeToggleButton(),
            const SizedBox(width: 8),

            // Exclamation Status Button (!)
            Container(
              margin: const EdgeInsets.only(right: 16),
              child: Material(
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
                      boxShadow: [
                        BoxShadow(
                          color: isDark ? Colors.black.withValues(alpha: 0.3) : AppColors.brandTeal.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.priority_high_rounded,
                      size: 19,
                      color: isDark ? AppColors.brandMint : AppColors.brandOceanic,
                    ),
                  ),
                ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(
              color: isDark ? AppColors.borderDark : AppColors.border,
              height: 1,
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveContentContainer(
            maxContentWidth: 650,
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 24,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Pending Class Notification Banner
                  if (widget.pendingOrgId != null) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.brandGold.withValues(alpha: 0.15),
                            AppColors.brandMint.withValues(alpha: 0.12),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.brandGold.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.brandGold.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.lock_clock_rounded,
                              color: AppColors.brandGold,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Undangan Sesi Talaqqi Menunggu',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? AppColors.textPrimaryDark : AppColors.brandDarkNavy,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Aktivasi akun Anda sekarang untuk langsung otomatis bergabung ke ruang kelas.',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Main Activation Card
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(
                      context.responsiveValue<double>(
                        mobile: 20,
                        tablet: 28,
                        desktop: 32,
                      ),
                    ),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.surfaceDark : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isDark ? AppColors.borderDark : AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.02),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Card Header Badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.brandTeal.withValues(alpha: 0.18)
                                : AppColors.brandOceanic.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'AKTIVASI PENGGUNA',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AppColors.brandMint : AppColors.brandOceanic,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        Text(
                          'Aktivasi Akun Wasl',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: context.responsiveValue<double>(
                              mobile: 22,
                              tablet: 26,
                              desktop: 28,
                            ),
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Masukkan nama lengkap dan kode aktivasi resmi yang telah Anda terima.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Divider(color: isDark ? AppColors.borderDark : AppColors.border, height: 1),
                        const SizedBox(height: 20),

                        // Section 1: Full Name Input
                        Text(
                          'Nama Lengkap',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _nameController,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Contoh: Ahmad Fadhil',
                            hintStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              color: isDark ? AppColors.textMutedDark : AppColors.textMuted,
                            ),
                            prefixIcon: const Icon(
                              Icons.person_outline_rounded,
                              color: AppColors.brandTeal,
                              size: 20,
                            ),
                            filled: true,
                            fillColor: isDark ? AppColors.surfaceElevatedDark : AppColors.background,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: isDark ? AppColors.borderDark : AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: isDark ? AppColors.borderDark : AppColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.brandTeal,
                                width: 1.8,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Silakan masukkan nama lengkap Anda';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 20),

                        // Section 2: Activation Code Input
                        Text(
                          'Kode Aktivasi',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _codeController,
                          textCapitalization: TextCapitalization.characters,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.0,
                            color: isDark ? AppColors.brandMint : AppColors.brandDarkNavy,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Contoh: WASL-2026-HQ',
                            hintStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              letterSpacing: 0.5,
                              color: isDark ? AppColors.textMutedDark : AppColors.textMuted,
                            ),
                            prefixIcon: const Icon(
                              Icons.vpn_key_outlined,
                              color: AppColors.brandTeal,
                              size: 20,
                            ),
                            filled: true,
                            fillColor: isDark ? AppColors.surfaceElevatedDark : AppColors.background,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: isDark ? AppColors.borderDark : AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: isDark ? AppColors.borderDark : AppColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.brandTeal,
                                width: 1.8,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Silakan masukkan kode aktivasi';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 12),

                        // Info hint
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 15,
                              color: AppColors.brandTeal,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Peran Anda (Pengajar atau Santri) akan diverifikasi otomatis oleh sistem berdasarkan kode aktivasi.',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 28),

                        // Section 3: Activation Action Button
                        SizedBox(
                          width: double.infinity,
                          child: InkWell(
                            onTap: _isLoading ? null : _handleActivation,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              decoration: BoxDecoration(
                                gradient: isDark ? AppColors.darkButtonGradient : AppColors.primaryButtonGradient,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isDark ? AppColors.brandTeal : AppColors.brandOceanic)
                                        .withValues(alpha: 0.25),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            Colors.white,
                                          ),
                                        ),
                                      )
                                    : Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.verified_user_outlined,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Aktivasi Akun',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
