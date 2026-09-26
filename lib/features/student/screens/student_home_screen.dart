import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/theme_toggle_button.dart';
import '../../auth/screens/activation_screen.dart';
import '../../talaqqi/screens/talaqqi_screen_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../application/providers/student_controller.dart';
import '../../auth/presentation/widgets/livekit_status_modal.dart';
import '../presentation/widgets/student_app_bar.dart';

class StudentHomeScreen extends ConsumerStatefulWidget {
  final String? initialDisplayName;
  final String? initialOrgName;

  const StudentHomeScreen({
    super.key,
    this.initialDisplayName,
    this.initialOrgName,
  });

  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(studentControllerProvider.notifier).loadSessionAndOrgData(
          initialDisplayName: widget.initialDisplayName,
          initialOrgName: widget.initialOrgName,
        );
        AppUpdateService.showUpdateDialogIfNeeded(context);
        AppUpdateService.startPeriodicUpdateCheck(context);
      }
    });
  }

  @override
  void dispose() {
    AppUpdateService.stopPeriodicUpdateCheck();
    super.dispose();
  }

  bool _isNameMatching(String a, String b) {
    final cleanA = a.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanB = b.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleanA.isNotEmpty && cleanA == cleanB;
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
              child: const Icon(Icons.logout_rounded,
                  color: AppColors.danger, size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Keluar Akun Santri?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color:
                    isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
              ),
            ),
          ],
        ),
        content: Text(
          'Aktivasi santri pada perangkat ini akan di-reset. Anda dapat login kembali menggunakan Kode Santri Anda.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color:
                isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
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
                MaterialPageRoute(
                    builder: (context) => const ActivationScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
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

  static const int _kHalaqohMaxSantri = 10;

  bool _isHalaqohSession(String classType, String halaqohName) {
    return classType.toLowerCase() == 'halaqoh' ||
        halaqohName.toLowerCase().contains('halaqoh');
  }

  bool _isHalaqohFull() {
    final state = ref.read(studentControllerProvider);
    return _isHalaqohSession(state.activeClassType, state.activeHalaqohName) &&
        state.activeStudentCount >= _kHalaqohMaxSantri;
  }

  void _showRoomOccupiedInfo() {
    final state = ref.read(studentControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.brandGold.withValues(alpha: 0.3)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_clock_rounded, color: Color(0xFFF59E0B), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Sesi Privat Sedang Berlangsung',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppColors.brandDarkNavy,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Ustadz $state.activeTeacherName saat ini sedang menyimak $state.activeStudentName secara 1-on-1. Mohon menunggu sebentar hingga giliran Anda.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: isDark ? Colors.white70 : AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandOceanic,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(
                'Baik, Saya Menunggu',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showHalaqohFullInfo() {
    final state = ref.read(studentControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.brandGold.withValues(alpha: 0.3)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.groups_rounded, color: Color(0xFFF59E0B), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Kelas Halaqoh Penuh',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppColors.brandDarkNavy,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Kelas Ustadz $state.activeTeacherName sudah mencapai batas $_kHalaqohMaxSantri santri (total 11 orang termasuk ustadz). Mohon menunggu hingga ada kursi kosong.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: isDark ? Colors.white70 : AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandOceanic,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(
                'Baik, Saya Menunggu',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleJoinSession() async {
    final state = ref.read(studentControllerProvider);
    if (!state.isTeacherLive) return;

    final isHalaqoh = state.activeClassType.toLowerCase() == 'halaqoh' ||
        state.activeHalaqohName.toLowerCase().contains('halaqoh');
    final isPrivateOccupied = !isHalaqoh &&
        state.activeStudentCount > 0 &&
        state.activeStudentName.trim().isNotEmpty &&
        !_isNameMatching(state.activeStudentName, state.displayName);

    if (isPrivateOccupied) {
      _showRoomOccupiedInfo();
      return;
    }

    if (isHalaqoh) {
      int liveCount = state.activeStudentCount;
      try {
        final latest = await SupabaseService.fetchActiveSession(state.orgId);
        if (latest != null) {
          liveCount = (latest['active_student_count'] as num?)?.toInt() ?? liveCount;

        }
      } catch (_) {}
      if (liveCount >= _kHalaqohMaxSantri) {
        if (mounted) _showHalaqohFullInfo();
        return;
      }
    }

    String effectiveRoom = state.activeRoomName;
    if (effectiveRoom.isEmpty || effectiveRoom.endsWith('_closed')) {
      final active = await SupabaseService.fetchActiveSession(state.orgId);
      if (active != null && active['room_name'] != null && !active['room_name'].toString().endsWith('_closed')) {
        effectiveRoom = active['room_name'].toString();
      }
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => TalaqqiScreenRouter(
          guruName: state.activeTeacherName,
          orgName: state.orgName,
          santriName: state.displayName,
          orgId: state.orgId,
          isGuru: false,
          classType: state.activeClassType,
          roomName: effectiveRoom,
        ),
      ),
    );
    if (mounted) {
      ref.read(studentControllerProvider.notifier).loadSessionAndOrgData(
        initialDisplayName: widget.initialDisplayName,
        initialOrgName: widget.initialOrgName,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(studentControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final logoSize = context.responsiveValue<double>(
      mobile: 62,
      tablet: 72,
      desktop: 78,
    );

    if (state.isLoading) {
      return Scaffold(
        backgroundColor:
            isDark ? AppColors.backgroundDark : AppColors.background,
        body: const Center(
            child: CircularProgressIndicator(color: AppColors.brandTeal)),
      );
    }

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.background,
      appBar: StudentAppBar(
        onShowLiveKitStatus: () => showLiveKitStatusModal(context),
        onLogout: _handleLogout,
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
                // 1. KETERANGAN LEMBAGA & PROFILE SANTRI
                // ================================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color:
                          isDark ? AppColors.borderDark : AppColors.borderLight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.brandTeal
                              .withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.brandTeal.withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: AppColors.brandTeal,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    state.orgName,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? AppColors.textPrimaryDark
                                          : AppColors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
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
                              state.packageType.contains('personal')
                                  ? 'Kelas Ustadz Mandiri'
                                  : 'Halaqoh Santri Lembaga',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.brandMint,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Santri: ${state.displayName} • Pengampu: ${state.activeTeacherName}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                color: isDark
                                    ? AppColors.textMutedDark
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // ================================================================
                // 2. HERO CARD: LIVE TALAQQI JOINER (SANTRI SANCTUARY)
                // ================================================================
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: isDark
                        ? const LinearGradient(
                            colors: [Color(0xFF0F2B2C), Color(0xFF0B1E26)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : const LinearGradient(
                            colors: [Color(0xFF2C5364), Color(0xFF203A43)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.4)
                            : AppColors.brandOceanic.withValues(alpha: 0.25),
                        offset: const Offset(0, 8),
                        blurRadius: 24,
                      ),
                    ],
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF1B4345)
                          : Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Live Status Row
                      Builder(
                        builder: (context) {
                          final isHalaqoh = state.activeClassType.toLowerCase() == 'halaqoh' ||
                              state.activeHalaqohName.toLowerCase().contains('halaqoh');
                          final currentClassName = isHalaqoh ? 'Kelas Halaqoh' : 'Kelas Private';
                          final isPrivateOccupied = !isHalaqoh &&
                              state.activeStudentCount > 0 &&
                              state.activeStudentName.trim().isNotEmpty &&
                              !_isNameMatching(state.activeStudentName, state.displayName);
                          final isHalaqohFull = _isHalaqohFull();
                          final isJoinLocked = isPrivateOccupied || isHalaqohFull;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: state.isTeacherLive
                                                ? (isJoinLocked
                                                    ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                                                    : AppColors.liveIndicator.withValues(alpha: 0.2))
                                                : Colors.white.withValues(alpha: 0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            state.isTeacherLive
                                                ? (isJoinLocked
                                                    ? Icons.lock_clock_rounded
                                                    : Icons.sensors_rounded)
                                                : Icons.sensors_off_rounded,
                                            color: state.isTeacherLive
                                                ? (isJoinLocked
                                                    ? const Color(0xFFF59E0B)
                                                    : AppColors.liveIndicator)
                                                : Colors.white60,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                state.isTeacherLive
                                                    ? (isPrivateOccupied
                                                        ? 'SESI PRIVAT TERISI'
                                                        : (isHalaqohFull
                                                            ? 'KELAS HALAQOH PENUH'
                                                            : 'USTADZ SEDANG LIVE'))
                                                    : 'BELUM ADA SESI AKTIF',
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.8,
                                                  color: state.isTeacherLive
                                                      ? (isJoinLocked
                                                          ? const Color(0xFFF59E0B)
                                                          : AppColors.liveIndicator)
                                                      : Colors.white60,
                                                ),
                                              ),
                                              Text(
                                                state.isTeacherLive
                                                    ? (isPrivateOccupied
                                                        ? 'Ustadz bersama $state.activeStudentName'
                                                        : (isHalaqohFull
                                                            ? '$_kHalaqohMaxSantri/$_kHalaqohMaxSantri santri sudah masuk'
                                                            : (state.activeTeacherName.isNotEmpty
                                                                ? '$state.activeTeacherName ($currentClassName)'
                                                                : currentClassName)))
                                                    : 'Menunggu Ustadz...',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),

                                  // Status Tag
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: state.isTeacherLive
                                          ? (isJoinLocked
                                              ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                                              : AppColors.brandMint.withValues(alpha: 0.15))
                                          : Colors.white.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: state.isTeacherLive
                                          ? (isJoinLocked
                                              ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                                              : AppColors.brandMint.withValues(alpha: 0.35))
                                          : Colors.white.withValues(alpha: 0.15),
                                      ),
                                    ),
                                    child: Text(
                                      state.isTeacherLive
                                          ? (isPrivateOccupied
                                              ? 'Sesi Terisi'
                                              : (isHalaqohFull ? 'Penuh 10/10' : currentClassName))
                                          : 'Offline',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: state.isTeacherLive
                                            ? (isJoinLocked ? const Color(0xFFFBBF24) : AppColors.brandMint)
                                            : Colors.white60,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 20),

                              // Big 1-Tap Join Button (Disabled saat ustadz belum live)
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: state.isTeacherLive ? _toggleJoinSession : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: state.isTeacherLive
                                        ? (isJoinLocked
                                            ? const Color(0xFFD97706)
                                            : AppColors.brandMint)
                                        : Colors.white.withValues(alpha: 0.08),
                                    foregroundColor: state.isTeacherLive
                                        ? (isJoinLocked
                                            ? Colors.white
                                            : AppColors.brandDarkNavy)
                                        : Colors.white38,
                                    disabledBackgroundColor:
                                        Colors.white.withValues(alpha: 0.08),
                                    disabledForegroundColor: Colors.white38,
                                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: state.isTeacherLive
                                            ? Colors.transparent
                                            : Colors.white.withValues(alpha: 0.12),
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        state.isTeacherLive
                                            ? (isJoinLocked
                                                ? Icons.lock_clock_rounded
                                                : Icons.meeting_room_rounded)
                                            : Icons.hourglass_top_rounded,
                                        size: 20,
                                        color: state.isTeacherLive
                                            ? (isJoinLocked
                                                ? Colors.white
                                                : AppColors.brandDarkNavy)
                                            : Colors.white38,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          state.isTeacherLive
                                              ? (isPrivateOccupied
                                                  ? 'Sesi Privat Sedang Berlangsung'
                                                  : (isHalaqohFull
                                                      ? 'Kelas Halaqoh Penuh'
                                                      : 'Masuk $currentClassName'))
                                              : 'Menunggu Ustadz...',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 14.5,
                                            fontWeight: state.isTeacherLive
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            letterSpacing: 0.2,
                                            color: state.isTeacherLive
                                                ? (isJoinLocked
                                                    ? Colors.white
                                                    : AppColors.brandDarkNavy)
                                                : Colors.white38,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ================================================================
                // 3. ADAB & PANDUAN BELAJAR TALAQQI (DIPERTAHANKAN)
                // ================================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? AppColors.borderDark
                          : AppColors.borderLight,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.lightbulb_outline_rounded,
                          color: AppColors.brandGold, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Adab Talaqqi: Bersuci sebelum membaca Al-Qur\'an, gunakan headset agar makhraj Ustadz terdengar jernih, dan simak dengan seksama.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
