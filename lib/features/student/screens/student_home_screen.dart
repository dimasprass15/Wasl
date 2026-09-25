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

class StudentHomeScreen extends StatefulWidget {
  final String? initialDisplayName;
  final String? initialOrgName;

  const StudentHomeScreen({
    super.key,
    this.initialDisplayName,
    this.initialOrgName,
  });

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  String _displayName = 'Santri';
  String _orgName = 'Lembaga Wasl';
  String _packageType = 'lembaga';
  String _orgId = '';
  bool _isLoading = true;

  // Live status from Ustadz
  bool _isTeacherLive = false;
  String _activeClassType = 'private'; // 'private' or 'halaqoh'
  String _activeHalaqohName = "Kelas Private";
  String _activeTeacherName = "Ustadz Pengampu";
  String _activeRoomName = '';
  int _activeStudentCount = 0;
  String _activeStudentName = '';
  StreamSubscription<Map<String, dynamic>>? _sessionSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadSessionAndOrgData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateService.showUpdateDialogIfNeeded(context);
        AppUpdateService.startPeriodicUpdateCheck(context);
      }
    });
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _pollTimer?.cancel();
    AppUpdateService.stopPeriodicUpdateCheck();
    super.dispose();
  }

  bool _isSessionPayloadFresh(Map<String, dynamic> data) {
    if (data.containsKey('is_live') && data['is_live'] != true) return false;
    if (!data.containsKey('is_live') && !_isTeacherLive) return false;
    final roomName = data.containsKey('room_name')
        ? (data['room_name'] ?? '').toString()
        : _activeRoomName;
    if (roomName.endsWith('_closed')) return false;
    return true;
  }

  void _managePollingTimer(bool isLive) {
    if (isLive) {
      _pollTimer?.cancel();
      _pollTimer = null;
    } else {
      if (_pollTimer == null || !_pollTimer!.isActive) {
        _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
          if (!mounted || _isTeacherLive) {
            _pollTimer?.cancel();
            _pollTimer = null;
            return;
          }
          if (_orgId.isNotEmpty) {
            try {
              final active = await SupabaseService.fetchActiveSession(_orgId);
              if (active != null && mounted) {
                _applySessionData(active);
              }
            } catch (_) {}
          }
        });
      }
    }
  }

  bool _isNameMatching(String a, String b) {
    final cleanA = a.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanB = b.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleanA.isNotEmpty && cleanA == cleanB;
  }

  void _applySessionData(Map<String, dynamic> data) {
    if (!mounted) return;

    final hasExplicitLive = data.containsKey('is_live');
    final isLive = hasExplicitLive ? _isSessionPayloadFresh(data) : _isTeacherLive;
    final rawRoomName = data.containsKey('room_name')
        ? (data['room_name'] ?? '').toString()
        : _activeRoomName;
    final roomName = (!isLive || rawRoomName.endsWith('_closed')) ? '' : rawRoomName;

    final rawClassType = (data['class_type'] ?? _activeClassType).toString().toLowerCase();
    final classType = rawClassType.contains('halaqoh') ? 'halaqoh' : 'private';
    final teacherName = (data['teacher_name'] != null && (data['teacher_name'] as String).trim().isNotEmpty)
        ? data['teacher_name'].toString().trim()
        : _activeTeacherName;
    final rawTitle = data['halaqoh_title']?.toString().trim();
    final halaqohTitle = (rawTitle != null && rawTitle.isNotEmpty)
        ? rawTitle
        : (classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private');

    int studentCount = _activeStudentCount;
    String studentName = _activeStudentName;
    if (!isLive) {
      studentCount = 0;
      studentName = '';
    } else {
      if (data.containsKey('active_student_count') && data['active_student_count'] != null) {
        studentCount = (data['active_student_count'] as num).toInt();
      }
      if (data.containsKey('active_student_name')) {
        studentName = (data['active_student_name'] ?? '').toString().trim();
      }
    }

    if (_isTeacherLive != isLive ||
        _activeRoomName != roomName ||
        _activeClassType != classType ||
        _activeTeacherName != teacherName ||
        _activeHalaqohName != halaqohTitle ||
        _activeStudentCount != studentCount ||
        _activeStudentName != studentName) {
      setState(() {
        _isTeacherLive = isLive;
        _activeRoomName = roomName;
        _activeClassType = classType;
        _activeTeacherName = teacherName;
        _activeHalaqohName = halaqohTitle;
        _activeStudentCount = studentCount;
        _activeStudentName = studentName;
      });
    }

    _managePollingTimer(isLive);
  }

  Future<void> _loadSessionAndOrgData() async {
    final session = await SupabaseService.getLocalUserSession();
    final orgData = await SupabaseService.fetchOrganizationDetails();
    final effectiveOrgId = session['orgId'] ?? orgData['id'] ?? '';

    final activeSession = await SupabaseService.fetchActiveSession(effectiveOrgId);

    if (mounted) {
      setState(() {
        _displayName =
            session['displayName'] ?? widget.initialDisplayName ?? 'Santri';
        _orgName = orgData['name'] ??
            session['orgName'] ??
            widget.initialOrgName ??
            'Lembaga Wasl';
        _packageType =
            orgData['package_type'] ?? session['packageType'] ?? 'lembaga';
        _orgId = effectiveOrgId;
        _isLoading = false;
      });

      if (activeSession != null) {
        _applySessionData(activeSession);
      }

      // Berlangganan Real-Time ke sesi Ustadz via WebSocket Presence & Broadcast
      _sessionSub?.cancel();
      _sessionSub = SupabaseService.subscribeToTalaqqiSession(
        orgId: effectiveOrgId,
        onSessionUpdate: (data) {
          _applySessionData(data);
        },
        onMushafSync: (_) {},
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
                            'Status Koneksi Talaqqi Santri',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.brandDarkNavy,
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
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondary,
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
                Divider(
                    color: isDark ? AppColors.borderDark : AppColors.border,
                    height: 1),
                const SizedBox(height: 16),
                _buildModalInfoTile(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Audio Jernih Khusus Al-Qur\'an',
                  subtitle:
                      'Opus 48kHz stereo codec untuk kejelasan makhraj huruf & tajwid.',
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildModalInfoTile(
                  icon: Icons.speed_rounded,
                  title: 'Ultra Low-Latency Wasl Direct',
                  subtitle:
                      'Transmisi audio real-time sub-150ms tanpa delay yang mengganggu.',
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
        border: Border.all(
            color: isDark ? AppColors.borderDark : AppColors.borderLight),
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
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondary,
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
    return _isHalaqohSession(_activeClassType, _activeHalaqohName) &&
        _activeStudentCount >= _kHalaqohMaxSantri;
  }

  void _showRoomOccupiedInfo() {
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
          'Ustadz $_activeTeacherName saat ini sedang menyimak $_activeStudentName secara 1-on-1. Mohon menunggu sebentar hingga giliran Anda.',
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
          'Kelas Ustadz $_activeTeacherName sudah mencapai batas $_kHalaqohMaxSantri santri (total 11 orang termasuk ustadz). Mohon menunggu hingga ada kursi kosong.',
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
    if (!_isTeacherLive) return;

    final isHalaqoh = _activeClassType.toLowerCase() == 'halaqoh' ||
        _activeHalaqohName.toLowerCase().contains('halaqoh');
    final isPrivateOccupied = !isHalaqoh &&
        _activeStudentCount > 0 &&
        _activeStudentName.trim().isNotEmpty &&
        !_isNameMatching(_activeStudentName, _displayName);

    if (isPrivateOccupied) {
      _showRoomOccupiedInfo();
      return;
    }

    if (isHalaqoh) {
      int liveCount = _activeStudentCount;
      try {
        final latest = await SupabaseService.fetchActiveSession(_orgId);
        if (latest != null) {
          liveCount = (latest['active_student_count'] as num?)?.toInt() ?? liveCount;
          if (mounted && liveCount != _activeStudentCount) {
            setState(() => _activeStudentCount = liveCount);
          }
        }
      } catch (_) {}
      if (liveCount >= _kHalaqohMaxSantri) {
        if (mounted) _showHalaqohFullInfo();
        return;
      }
    }

    String effectiveRoom = _activeRoomName;
    if (effectiveRoom.isEmpty || effectiveRoom.endsWith('_closed')) {
      final active = await SupabaseService.fetchActiveSession(_orgId);
      if (active != null && active['room_name'] != null && !active['room_name'].toString().endsWith('_closed')) {
        effectiveRoom = active['room_name'].toString();
      }
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => TalaqqiScreenRouter(
          guruName: _activeTeacherName,
          orgName: _orgName,
          santriName: _displayName,
          orgId: _orgId,
          isGuru: false,
          classType: _activeClassType,
          roomName: effectiveRoom,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _isTeacherLive = false;
        _activeRoomName = '';
        _activeStudentCount = 0;
        _activeStudentName = '';
      });
      _loadSessionAndOrgData();
    }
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
        backgroundColor:
            isDark ? AppColors.backgroundDark : AppColors.background,
        body: const Center(
            child: CircularProgressIndicator(color: AppColors.brandTeal)),
      );
    }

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
                        color: isDark
                            ? AppColors.textPrimaryDark
                            : AppColors.brandDarkNavy,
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
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondary,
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
                        color: isDark
                            ? AppColors.textMutedDark
                            : AppColors.textMuted,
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
              tooltip: 'Keluar Akun Santri',
              style: IconButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.surfaceElevatedDark : AppColors.surface,
                side: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.border,
                ),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.logout_rounded,
                  color: AppColors.danger, size: 19),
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
                                    _orgName,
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
                              _packageType.contains('personal')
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
                              'Santri: $_displayName • Pengampu: $_activeTeacherName',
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
                          final isHalaqoh = _activeClassType.toLowerCase() == 'halaqoh' ||
                              _activeHalaqohName.toLowerCase().contains('halaqoh');
                          final currentClassName = isHalaqoh ? 'Kelas Halaqoh' : 'Kelas Private';
                          final isPrivateOccupied = !isHalaqoh &&
                              _activeStudentCount > 0 &&
                              _activeStudentName.trim().isNotEmpty &&
                              !_isNameMatching(_activeStudentName, _displayName);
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
                                            color: _isTeacherLive
                                                ? (isJoinLocked
                                                    ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                                                    : AppColors.liveIndicator.withValues(alpha: 0.2))
                                                : Colors.white.withValues(alpha: 0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            _isTeacherLive
                                                ? (isJoinLocked
                                                    ? Icons.lock_clock_rounded
                                                    : Icons.sensors_rounded)
                                                : Icons.sensors_off_rounded,
                                            color: _isTeacherLive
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
                                                _isTeacherLive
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
                                                  color: _isTeacherLive
                                                      ? (isJoinLocked
                                                          ? const Color(0xFFF59E0B)
                                                          : AppColors.liveIndicator)
                                                      : Colors.white60,
                                                ),
                                              ),
                                              Text(
                                                _isTeacherLive
                                                    ? (isPrivateOccupied
                                                        ? 'Ustadz bersama $_activeStudentName'
                                                        : (isHalaqohFull
                                                            ? '$_kHalaqohMaxSantri/$_kHalaqohMaxSantri santri sudah masuk'
                                                            : (_activeTeacherName.isNotEmpty
                                                                ? '$_activeTeacherName ($currentClassName)'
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
                                      color: _isTeacherLive
                                          ? (isJoinLocked
                                              ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                                              : AppColors.brandMint.withValues(alpha: 0.15))
                                          : Colors.white.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: _isTeacherLive
                                          ? (isJoinLocked
                                              ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                                              : AppColors.brandMint.withValues(alpha: 0.35))
                                          : Colors.white.withValues(alpha: 0.15),
                                      ),
                                    ),
                                    child: Text(
                                      _isTeacherLive
                                          ? (isPrivateOccupied
                                              ? 'Sesi Terisi'
                                              : (isHalaqohFull ? 'Penuh 10/10' : currentClassName))
                                          : 'Offline',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: _isTeacherLive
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
                                  onPressed: _isTeacherLive ? _toggleJoinSession : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isTeacherLive
                                        ? (isJoinLocked
                                            ? const Color(0xFFD97706)
                                            : AppColors.brandMint)
                                        : Colors.white.withValues(alpha: 0.08),
                                    foregroundColor: _isTeacherLive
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
                                        color: _isTeacherLive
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
                                        _isTeacherLive
                                            ? (isJoinLocked
                                                ? Icons.lock_clock_rounded
                                                : Icons.meeting_room_rounded)
                                            : Icons.hourglass_top_rounded,
                                        size: 20,
                                        color: _isTeacherLive
                                            ? (isJoinLocked
                                                ? Colors.white
                                                : AppColors.brandDarkNavy)
                                            : Colors.white38,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          _isTeacherLive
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
                                            fontWeight: _isTeacherLive
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            letterSpacing: 0.2,
                                            color: _isTeacherLive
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
