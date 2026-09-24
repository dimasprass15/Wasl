import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/pdf_storage_service.dart';
import '../../../core/utils/pdf_picker/pdf_picker.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/theme_toggle_button.dart';
import '../../auth/screens/activation_screen.dart';
import '../../talaqqi/models/pdf_session_model.dart';
import '../../talaqqi/screens/private_talaqqi_screen.dart';
import '../../talaqqi/screens/halaqoh_talaqqi_screen.dart';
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
  StreamSubscription<Map<String, dynamic>>? _sessionSub;
  Timer? _pollTimer;
  DateTime? _lastSessionEndedTime;

  // Persiapan Dokumen PDF Sesi (Maksimal 2 File)
  final List<SessionPdfItem> _uploadedPdfs = [];
  bool _isUploadingPdf = false;

  Future<void> _pickAndUploadPdf() async {
    if (_uploadedPdfs.length >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Batas maksimum adalah 2 file PDF per sesi kelas.')),
      );
      return;
    }

    try {
      final picked = await pickPdfFile();
      if (picked == null) return;

      // Cek batas ukuran maksimal 25 MB
      if (picked.size > 25 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Ukuran file melebihi batas 25 MB.')),
          );
        }
        return;
      }

      setState(() => _isUploadingPdf = true);

      final effectiveRoomId = _orgId.isNotEmpty ? _orgId : 'temp_${DateTime.now().millisecondsSinceEpoch}';
      final uploaded = await PdfStorageService.uploadSessionPdf(
        roomId: effectiveRoomId,
        fileName: picked.name,
        fileBytes: picked.bytes,
      );

      if (mounted) {
        setState(() {
          _isUploadingPdf = false;
          if (uploaded != null) {
            _uploadedPdfs.add(uploaded);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingPdf = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih file: $e')),
        );
      }
    }
  }

  void _removePdf(int index) {
    if (index >= 0 && index < _uploadedPdfs.length) {
      final item = _uploadedPdfs[index];
      PdfStorageService.deletePdfByPath(item.storagePath);
      setState(() {
        _uploadedPdfs.removeAt(index);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSessionAndOrgData();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _orgId.isNotEmpty) {
        _checkActiveSession();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateService.showUpdateDialogIfNeeded(context);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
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

  bool _isSessionPayloadFresh(Map<String, dynamic> data) {
    if (data['is_live'] != true) return false;
    final rawUpdatedAt = data['updated_at'];
    if (rawUpdatedAt == null) return true;
    try {
      final rawStr = rawUpdatedAt.toString().trim();
      DateTime? dt;
      if (rawStr.endsWith('Z') || rawStr.contains('+') || RegExp(r'-\d\d:\d\d').hasMatch(rawStr)) {
        dt = DateTime.tryParse(rawStr)?.toUtc();
      } else {
        final p = DateTime.tryParse(rawStr);
        if (p != null) {
          dt = DateTime.utc(p.year, p.month, p.day, p.hour, p.minute, p.second);
        }
      }
      if (dt != null) {
        final diff = DateTime.now().toUtc().difference(dt).inSeconds;
        return diff <= 90;
      }
    } catch (_) {}
    return true;
  }

  Future<void> _checkActiveSession() async {
    if (_orgId.isEmpty) return;
    // Jika guru baru saja mengakhiri sesi dalam 10 detik terakhir,
    // tolak sinyal is_live=false dari DB (latency echo), tapi TETAP proses is_live=true (sesi baru).
    try {
      final active = await SupabaseService.fetchActiveSession(_orgId);
      if (active != null && mounted) {
        final isLiveFresh = _isSessionPayloadFresh(active);
        final classType = active['class_type'] ?? 'private';

        // Jika dalam cool-down & sinyal adalah non-live → abaikan (mencegah flicker dari DB lag)
        if (!isLiveFresh &&
            _lastSessionEndedTime != null &&
            DateTime.now().difference(_lastSessionEndedTime!).inSeconds < 10) {
          if (_isSessionLive) {
            setState(() => _isSessionLive = false);
          }
          return;
        }

        // Jika di DB masih tercatat is_live: true tapi sudah stale, bersihkan di DB.
        if (active['is_live'] == true && !isLiveFresh) {
          SupabaseService.setTalaqqiSessionState(
            orgId: _orgId,
            teacherName: _displayName,
            roomName: 'room_$_orgId',
            isLive: false,
            classType: classType,
          );
        }

        if (_isSessionLive != isLiveFresh || _activeSessionClassType != classType) {
          setState(() {
            _isSessionLive = isLiveFresh;
            _activeSessionClassType = classType;
            if (isLiveFresh) {
              _selectedClassType = classType;
            }
          });
        }
      } else if (mounted && _isSessionLive) {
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
          final isLive = _isSessionPayloadFresh(data);
          final classType = data['class_type'] ?? 'private';

          // Selama cool-down (10 detik setelah akhiri sesi), hanya abaikan sinyal is_live=false.
          // Sinyal is_live=true (sesi baru dari guru) HARUS tetap diproses!
          if (!isLive &&
              _lastSessionEndedTime != null &&
              DateTime.now().difference(_lastSessionEndedTime!).inSeconds < 10) {
            return;
          }

          // Jika sesi baru dimulai, reset cool-down timer agar tidak lagi memblokir update
          if (isLive && _lastSessionEndedTime != null) {
            _lastSessionEndedTime = null;
          }

          if (_isSessionLive != isLive || _activeSessionClassType != classType) {
            setState(() {
              _isSessionLive = isLive;
              _activeSessionClassType = classType;
              if (isLive) {
                _selectedClassType = classType;
              }
            });
          }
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
    _lastSessionEndedTime = null; // Reset saat Guru membuka sesi baru
    final targetClassType = _isSessionLive ? _activeSessionClassType : _selectedClassType;
    final isHalaqoh = targetClassType.toLowerCase() == 'halaqoh';

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => isHalaqoh
            ? HalaqohTalaqqiScreen(
                guruName: _displayName,
                orgName: _orgName,
                orgId: _orgId,
                isGuru: true,
                classType: targetClassType,
                initialPdfs: List.from(_uploadedPdfs),
              )
            : PrivateTalaqqiScreen(
                guruName: _displayName,
                orgName: _orgName,
                orgId: _orgId,
                isGuru: true,
                classType: targetClassType,
                initialPdfs: List.from(_uploadedPdfs),
              ),
      ),
    ).then((endedSession) {
      if (mounted) {
        if (endedSession == true) {
          _lastSessionEndedTime = DateTime.now();
          setState(() {
            _isSessionLive = false;
            _uploadedPdfs.clear(); // Bersihkan list lokal ustadz setelah sesi berakhir
          });
        }
        _checkActiveSession();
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
                    const SizedBox(height: 16),

                    // ================================================================
                    // PERSIAPAN MATERI / KITAB PDF (MAKSIMAL 2 PDF)
                    // ================================================================
                    _buildPdfPreparationSection(isDark),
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

  Widget _buildPdfPreparationSection(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.menu_book_rounded, color: Color(0xFF38BDF8), size: 18),
              const SizedBox(width: 8),
              Text(
                'Materi Kitab / PDF (Maks 2)',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _uploadedPdfs.length == 2
                      ? const Color(0xFF0F766E).withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_uploadedPdfs.length}/2 File',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _uploadedPdfs.length == 2 ? const Color(0xFF2DD4BF) : Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Unggah kitab atau modul tajwid. PDF otomatis dihapus dari server saat kelas ditutup.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              color: Colors.white60,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),

          // Daftar PDF yang sudah diunggah
          if (_uploadedPdfs.isNotEmpty) ...[
            ..._uploadedPdfs.asMap().entries.map((entry) {
              final idx = entry.key;
              final pdf = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B).withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.picture_as_pdf_rounded, color: Colors.redAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pdf.fileName,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            pdf.formattedSize,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                      tooltip: 'Hapus PDF',
                      onPressed: () => _removePdf(idx),
                    ),
                  ],
                ),
              );
            }),
          ],

          // Tombol Upload Jika Kurang dari 2 File
          if (_uploadedPdfs.length < 2) ...[
            InkWell(
              onTap: _isUploadingPdf ? null : _pickAndUploadPdf,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Center(
                  child: _isUploadingPdf
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF38BDF8)),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF38BDF8).withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFF38BDF8), size: 16),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _uploadedPdfs.isEmpty ? 'Pilih & Unggah PDF Kitab' : 'Tambah PDF Ke-2',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF38BDF8),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
