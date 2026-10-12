import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';

class AppUpdateInfo {
  final String version;
  final String buildNumber;
  final DateTime updateTime;
  final String dayName;
  final String formattedDate;
  final String formattedTime;
  final List<String> changelog;

  AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.updateTime,
    required this.dayName,
    required this.formattedDate,
    required this.formattedTime,
    this.changelog = const [],
  });
}

class AppUpdateService {
  static const String _keyCachedVersion = 'wasl_app_installed_version';
  static const String _keyPendingNotice = 'wasl_pwa_pending_update_notice';
  static const String _keyLastUpdateTime = 'wasl_pwa_last_updated_time';
  static const String _keyLastUpdateVersion = 'wasl_pwa_last_updated_version';
  static const String _keyLastChangelog = 'wasl_app_last_changelog';

  static const List<String> _indoDays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  static const List<String> _indoMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  /// Format waktu ramah bahasa Indonesia (Hari, Tanggal, Jam WIB)
  static String formatIndoDay(DateTime dt) {
    return _indoDays[(dt.weekday - 1) % 7];
  }

  static String formatIndoDate(DateTime dt) {
    return '${dt.day} ${_indoMonths[(dt.month - 1) % 12]} ${dt.year}';
  }

  static String formatIndoTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m WIB';
  }

  static Timer? _periodicTimer;

  /// Memeriksa apakah aplikasi baru saja mengalami pembaruan (update)
  static Future<AppUpdateInfo?> checkAppUpdate() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      String currentVersion = '1.0.0';
      String buildNumber = '1';
      List<String> changelog = [];

      if (kIsWeb) {
        try {
          final uri = Uri.base.resolve('version.json?t=${DateTime.now().millisecondsSinceEpoch}');
          final res = await http.get(
            uri,
            headers: {
              'Cache-Control': 'no-cache, no-store, must-revalidate',
              'Pragma': 'no-cache',
            },
          );
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body) as Map<String, dynamic>;
            currentVersion = data['version'] ?? '1.0.0';
            buildNumber = data['build_number']?.toString() ?? '1';
            if (data['changelog'] is List) {
              changelog = (data['changelog'] as List).map((e) => e.toString()).toList();
            }
          }
        } catch (e) {
          debugPrint('[AppUpdateService] Web version check network error: $e');
        }
      } else {
        // Native APK (Android / iOS): Baca dari bundled assets/version.json
        try {
          final jsonStr = await rootBundle.loadString('assets/version.json');
          final data = jsonDecode(jsonStr) as Map<String, dynamic>;
          currentVersion = data['version'] ?? '1.0.0';
          buildNumber = data['build_number']?.toString() ?? '1';
          if (data['changelog'] is List) {
            changelog = (data['changelog'] as List).map((e) => e.toString()).toList();
          }
        } catch (_) {
          currentVersion = '1.0.0';
          buildNumber = '1';
        }
      }

      final versionIdentifier = '$currentVersion+$buildNumber';
      final cachedVersion = prefs.getString(_keyCachedVersion);

      if (cachedVersion == null) {
        // Pembukaan pertama kali atau setelah pembersihan cache: tampilkan info build saat ini
        final now = DateTime.now();
        await prefs.setString(_keyCachedVersion, versionIdentifier);
        await prefs.setBool(_keyPendingNotice, true);
        await prefs.setString(_keyLastUpdateTime, now.toIso8601String());
        await prefs.setString(_keyLastUpdateVersion, versionIdentifier);
        if (changelog.isNotEmpty) {
          await prefs.setStringList(_keyLastChangelog, changelog);
        }

        return AppUpdateInfo(
          version: currentVersion,
          buildNumber: buildNumber,
          updateTime: now,
          dayName: formatIndoDay(now),
          formattedDate: formatIndoDate(now),
          formattedTime: formatIndoTime(now),
          changelog: changelog,
        );
      }

      // Deteksi jika versi berbeda (Aplikasi baru saja diperbarui ke build baru)
      if (cachedVersion != versionIdentifier) {
        final now = DateTime.now();
        await prefs.setString(_keyCachedVersion, versionIdentifier);
        await prefs.setBool(_keyPendingNotice, true);
        await prefs.setString(_keyLastUpdateTime, now.toIso8601String());
        await prefs.setString(_keyLastUpdateVersion, versionIdentifier);
        if (changelog.isNotEmpty) {
          await prefs.setStringList(_keyLastChangelog, changelog);
        }

        return AppUpdateInfo(
          version: currentVersion,
          buildNumber: buildNumber,
          updateTime: now,
          dayName: formatIndoDay(now),
          formattedDate: formatIndoDate(now),
          formattedTime: formatIndoTime(now),
          changelog: changelog,
        );
      }

      // Jika ada notifikasi pending yang belum sempat ditampilkan ke pengguna
      bool hasPending = false;
      final rawPending = prefs.get(_keyPendingNotice);
      if (rawPending is bool) {
        hasPending = rawPending;
      } else if (rawPending is String) {
        hasPending = rawPending.toLowerCase() == 'true';
      }

      if (hasPending) {
        final savedTimeStr = prefs.getString(_keyLastUpdateTime);
        final savedTime = savedTimeStr != null
            ? (DateTime.tryParse(savedTimeStr) ?? DateTime.now())
            : DateTime.now();
        final savedVer = prefs.getString(_keyLastUpdateVersion) ?? versionIdentifier;

        final parts = savedVer.split('+');
        final v = parts.isNotEmpty ? parts[0] : currentVersion;
        final b = parts.length > 1 ? parts[1] : buildNumber;
        final savedLogs = prefs.getStringList(_keyLastChangelog) ?? changelog;

        return AppUpdateInfo(
          version: v,
          buildNumber: b,
          updateTime: savedTime,
          dayName: formatIndoDay(savedTime),
          formattedDate: formatIndoDate(savedTime),
          formattedTime: formatIndoTime(savedTime),
          changelog: savedLogs,
        );
      }
    } catch (e) {
      debugPrint('[AppUpdateService] Error checking update: $e');
    }
    return null;
  }

  /// Menandai bahwa notifikasi update telah dilihat oleh pengguna
  static Future<void> markNoticeDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyPendingNotice, false);
      await prefs.setString(_keyPendingNotice, 'false');
    } catch (_) {}
  }

  /// Menampilkan dialog popup update secara otomatis jika tersedia
  static Future<void> showUpdateDialogIfNeeded(BuildContext context) async {
    final updateInfo = await checkAppUpdate();
    if (updateInfo != null && context.mounted) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _AppUpdateDialog(info: updateInfo),
      );
      await markNoticeDismissed();
    }
  }

  /// Menjalankan pengecekan pembaruan berkala (misal tiap 60 detik) untuk mendeteksi deployment baru secara live
  static void startPeriodicUpdateCheck(BuildContext context, {Duration interval = const Duration(seconds: 60)}) {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(interval, (_) {
      if (context.mounted) {
        showUpdateDialogIfNeeded(context);
      }
    });
  }

  static void stopPeriodicUpdateCheck() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }
}

class _AppUpdateDialog extends StatelessWidget {
  final AppUpdateInfo info;

  const _AppUpdateDialog({required this.info});

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF090D1A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.35),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.20),
                blurRadius: 32,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.70),
                blurRadius: 20,
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Glowing Icon Badge
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF059669), Color(0xFF10B981)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.45),
                          blurRadius: 20,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Title
                  Text(
                    'Aplikasi Berhasil Diperbarui!',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Subtitle
                  Text(
                    'Wasl telah diperbarui otomatis ke versi terbaru dengan peningkatan stabilitas & fitur.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      color: Colors.white70,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Update Metadata Card (Hari, Tanggal, Jam, Versi)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Column(
                      children: [
                        _buildInfoRow(
                          icon: Icons.calendar_month_rounded,
                          iconColor: const Color(0xFF38BDF8),
                          label: 'Hari Pembaruan',
                          value: info.dayName,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Divider(color: Colors.white10, height: 1),
                        ),
                        _buildInfoRow(
                          icon: Icons.event_note_rounded,
                          iconColor: AppColors.brandGold,
                          label: 'Tanggal',
                          value: info.formattedDate,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Divider(color: Colors.white10, height: 1),
                        ),
                        _buildInfoRow(
                          icon: Icons.schedule_rounded,
                          iconColor: const Color(0xFF34D399),
                          label: 'Pukul / Jam',
                          value: info.formattedTime,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Divider(color: Colors.white10, height: 1),
                        ),
                        _buildInfoRow(
                          icon: Icons.verified_rounded,
                          iconColor: const Color(0xFFA78BFA),
                          label: 'Versi Rilis',
                          value: 'v${info.version} (Build ${info.buildNumber})',
                        ),
                      ],
                    ),
                  ),

                  // Catatan Pembaruan (Changelog) Section
                  if (info.changelog.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.20),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Icon(
                                  Icons.new_releases_rounded,
                                  size: 14,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Catatan Pembaruan (Changelog)',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ...info.changelog.map((log) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 4, right: 8),
                                  child: Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 13,
                                    color: Color(0xFF34D399),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    log,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      color: Colors.white.withValues(alpha: 0.85),
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Information Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: Color(0xFF10B981),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Aplikasi Anda selalu up-to-date ke versi terbaru.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            color: const Color(0xFF10B981),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Alhamdulillah, Lanjutkan',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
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

  Widget _buildInfoRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: iconColor),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12.5,
            color: Colors.white60,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
