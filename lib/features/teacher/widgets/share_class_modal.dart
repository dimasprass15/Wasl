import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/deep_link_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

class ShareClassModal extends StatefulWidget {
  final String orgId;
  final String orgName;
  final String teacherName;
  final String classType; // 'halaqoh' or 'private'

  const ShareClassModal({
    super.key,
    required this.orgId,
    required this.orgName,
    required this.teacherName,
    required this.classType,
  });

  static void show(
    BuildContext context, {
    required String orgId,
    required String orgName,
    required String teacherName,
    required String classType,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => ShareClassModal(
        orgId: orgId,
        orgName: orgName,
        teacherName: teacherName,
        classType: classType,
      ),
    );
  }

  @override
  State<ShareClassModal> createState() => _ShareClassModalState();
}

class _ShareClassModalState extends State<ShareClassModal> {
  bool _isCopied = false;
  late String _classLink;

  @override
  void initState() {
    super.initState();
    _classLink = DeepLinkService.generateClassLink(
      orgId: widget.orgId,
      classType: widget.classType,
      teacherName: widget.teacherName,
      orgName: widget.orgName,
    );
  }

  String _generateInvitationMessage() {
    final isHalaqoh = widget.classType.toLowerCase().contains('halaqoh');
    final classLabel = isHalaqoh ? 'Kelas Halaqoh' : 'Kelas Private';
    final teacher = widget.teacherName.trim().isNotEmpty ? widget.teacherName : 'Ustadz Pengampu';
    final org = widget.orgName.trim().isNotEmpty ? widget.orgName : 'Lembaga Wasl';

    return "Assalamu'alaikum Warahmatullahi Wabarakatuh.\n\n"
        "📖 *Undangan Sesi $classLabel Talaqqi Al-Qur'an Wasl*\n"
        "👨‍🏫 *Pengampu:* $teacher\n"
        "🏛️ *Lembaga:* $org\n\n"
        "Silakan klik tautan resmi di bawah ini untuk bergabung langsung ke ruang kelas:\n"
        "👉 $_classLink\n\n"
        "*(Catatan: Pastikan akun Wasl Anda telah teraktivasi untuk dapat masuk)*";
  }

  Future<void> _copyLinkToClipboard() async {
    await Clipboard.setData(ClipboardData(text: _classLink));
    HapticFeedback.mediumImpact();
    setState(() => _isCopied = true);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tautan kelas berhasil disalin ke Clipboard!',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.brandTeal,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _isCopied = false);
      }
    });
  }

  Future<void> _shareViaWhatsApp() async {
    final message = _generateInvitationMessage();
    final encodedMessage = Uri.encodeComponent(message);
    final waUrl = Uri.parse('https://wa.me/?text=$encodedMessage');

    try {
      if (await canLaunchUrl(waUrl)) {
        await launchUrl(waUrl, mode: LaunchMode.externalApplication);
      } else {
        await _copyLinkToClipboard();
      }
    } catch (e) {
      await _copyLinkToClipboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isHalaqoh = widget.classType.toLowerCase().contains('halaqoh');
    final classLabel = isHalaqoh ? 'Kelas Halaqoh' : 'Kelas Private';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.06),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 30,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        22,
        14,
        22,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: ResponsiveContentContainer(
        maxContentWidth: 560,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle Bar
              Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Header Title & Icon
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0284C7), Color(0xFF0EA5E9)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.share_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bagikan Tautan $classLabel',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : AppColors.brandDarkNavy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Undang santri terdaftar masuk langsung ke kelas',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white60 : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Divider(color: isDark ? Colors.white12 : AppColors.border, height: 1),
            const SizedBox(height: 16),

            // Box Preview Link
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link_rounded, color: AppColors.brandTeal, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _classLink,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.brandMint : AppColors.brandOceanic,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _copyLinkToClipboard,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _isCopied
                            ? AppColors.brandTeal
                            : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.white),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _isCopied
                              ? AppColors.brandTeal
                              : (isDark ? Colors.white12 : Colors.black12),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isCopied ? Icons.check_rounded : Icons.copy_rounded,
                            size: 14,
                            color: _isCopied
                                ? Colors.white
                                : (isDark ? Colors.white70 : AppColors.brandDarkNavy),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _isCopied ? 'Tersalin' : 'Salin',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _isCopied
                                  ? Colors.white
                                  : (isDark ? Colors.white70 : AppColors.brandDarkNavy),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Smart Link Description
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.brandTeal.withValues(alpha: 0.12)
                    : AppColors.brandLightMint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.brandTeal.withValues(alpha: 0.25),
                  width: 0.9,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.brandTeal,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Santri yang memiliki aplikasi Wasl di HP otomatis membuka aplikasi. Santri di laptop/iPhone otomatis membuka versi Web PWA.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.brandDarkNavy,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Action Buttons (WhatsApp & Salin)
            Row(
              children: [
                // Tombol Bagikan WhatsApp
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    onPressed: _shareViaWhatsApp,
                    icon: const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                    label: Text(
                      'Kirim ke WhatsApp',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // Tombol Salin Teks Lengkap
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed: _copyLinkToClipboard,
                    icon: Icon(
                      _isCopied ? Icons.check_circle_rounded : Icons.copy_rounded,
                      size: 16,
                      color: isDark ? Colors.white : AppColors.brandDarkNavy,
                    ),
                    label: Text(
                      _isCopied ? 'Tersalin' : 'Salin Teks',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : AppColors.brandDarkNavy,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isDark ? Colors.white24 : Colors.black12,
                        width: 1.2,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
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
    ),
  );
  }
}
