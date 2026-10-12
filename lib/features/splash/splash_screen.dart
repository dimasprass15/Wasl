import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive.dart';
import '../auth/screens/activation_screen.dart';
import '../student/screens/student_home_screen.dart';
import '../teacher/screens/teacher_home_screen.dart';
import '../talaqqi/screens/talaqqi_screen_router.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late AnimationController _progressController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();

    // Entrance animation controller (1.2 seconds)
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // Progressive loading bar controller (2.5 seconds: 0% -> 100%)
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
    );

    _scaleAnimation = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _fadeController,
        curve: const Interval(0.0, 0.9, curve: Curves.easeOutCubic),
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _fadeController,
        curve: const Interval(0.15, 0.95, curve: Curves.easeOutCubic),
      ),
    );

    // Smooth progressive fill curve from 0% to 100%
    _progressAnimation = CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeInOutCubic,
    );

    _fadeController.forward();
    _progressController.forward();

    // When progress bar finishes, check saved local session and navigate
    _progressController.addStatusListener((status) async {
      if (status == AnimationStatus.completed) {
        if (!mounted) return;
        final deepLinkParams = DeepLinkService.extractClassLinkParams();
        final session = await SupabaseService.getLocalUserSession();
        final role = session['role'];
        final displayName = session['displayName'];
        final orgName = session['orgName'];
        final orgId = session['orgId'];

        Widget targetScreen;

        if (deepLinkParams != null) {
          // Santri membuka tautan kelas (Smart Deep Link)
          final isActivated = role != null && role.isNotEmpty && displayName != null && displayName.isNotEmpty;

          if (isActivated) {
            // SUDAH AKTIVASI -> Langsung buka Ruang Talaqqi
            final targetOrgId = (deepLinkParams['orgId'] != null && deepLinkParams['orgId']!.isNotEmpty)
                ? deepLinkParams['orgId']!
                : (orgId ?? '');
            final targetClassType = deepLinkParams['classType'] ?? 'halaqoh';
            final targetTeacher = (deepLinkParams['teacherName'] != null && deepLinkParams['teacherName']!.isNotEmpty)
                ? deepLinkParams['teacherName']!
                : 'Ustadz Pengampu';
            final targetOrgName = (deepLinkParams['orgName'] != null && deepLinkParams['orgName']!.isNotEmpty)
                ? deepLinkParams['orgName']!
                : (orgName ?? 'Lembaga Wasl');
            final isGuru = role == 'ustadz';

            // Pengecekan Cross-Org: Santri terdaftar di Lembaga A tetapi mengklik tautan sesi Lembaga B
            final isCrossOrg = orgId != null &&
                orgId.isNotEmpty &&
                targetOrgId.isNotEmpty &&
                orgId.trim().toLowerCase() != targetOrgId.trim().toLowerCase();

            if (isCrossOrg && mounted) {
              await showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (dialogCtx) {
                  final isDark = Theme.of(context).brightness == Brightness.dark;
                  return AlertDialog(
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
                          child: const Icon(
                            Icons.block_rounded,
                            color: AppColors.danger,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Akses Kelas Ditolak',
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
                      'Tautan ini adalah sesi khusus santri "$targetOrgName".\n\nAkun Anda saat ini terdaftar di "${orgName ?? 'Lembaga Lain'}". Untuk dapat mengikuti kelas ini, Anda harus terdaftar dan memiliki Kode Aktivasi resmi dari $targetOrgName.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        height: 1.5,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
                      ),
                    ),
                    actions: [
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandDarkNavy,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          child: Text(
                            'Kembali ke Beranda',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );

              // Santri ditolak masuk kelas lembaga lain -> selalu arahkan ke Beranda lembaganya sendiri
              final fallbackScreen = isGuru
                  ? TeacherHomeScreen(
                      initialDisplayName: displayName,
                      initialOrgName: orgName,
                    )
                  : StudentHomeScreen(
                      initialDisplayName: displayName,
                      initialOrgName: orgName,
                    );
              if (mounted) {
                _navigateTo(fallbackScreen);
              }
              return;
            }

            targetScreen = TalaqqiScreenRouter(
              guruName: isGuru ? displayName : targetTeacher,
              orgName: targetOrgName,
              santriName: isGuru ? '' : displayName,
              orgId: targetOrgId,
              isGuru: isGuru,
              classType: targetClassType,
            );
          } else {
            // BELUM AKTIVASI -> Simpan tautan tertunda & Arahkan ke Layar Aktivasi
            await DeepLinkService.savePendingClassJoin(deepLinkParams);
            targetScreen = ActivationScreen(
              pendingOrgId: deepLinkParams['orgId'],
              pendingClassType: deepLinkParams['classType'],
            );
          }
        } else {
          // Buka normal tanpa deep link
          if (role == 'ustadz') {
            targetScreen = TeacherHomeScreen(
              initialDisplayName: displayName,
              initialOrgName: orgName,
            );
          } else if (role == 'santri') {
            targetScreen = StudentHomeScreen(
              initialDisplayName: displayName,
              initialOrgName: orgName,
            );
          } else {
            targetScreen = const ActivationScreen();
          }
        }

        if (mounted) {
          _navigateTo(targetScreen);
        }
      }
    });
  }

  void _navigateTo(Widget targetScreen) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  Widget _buildAnimatedLogo(double logoSize) {
    return AnimatedBuilder(
      animation: _fadeController,
      builder: (context, child) {
        return FadeTransition(
          opacity: _fadeAnimation,
          child: Transform.scale(
            scale: _scaleAnimation.value,
            child: SlideTransition(
              position: _slideAnimation,
              child: SizedBox(
                width: logoSize,
                height: logoSize,
                child: Image.asset(
                  'assets/logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Center(
                      child: Text(
                        'WASL',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppColors.brandOceanic,
                          letterSpacing: 4,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomSection(double taglineSize, bool isLandscape, bool isDark) {
    return Padding(
      padding: EdgeInsets.only(
        top: isLandscape ? 12 : 0,
        bottom: isLandscape ? 16 : 36,
      ),
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Tagline
            Text(
              'Seamless Quranic Connection',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: taglineSize,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 16),

            // Progressive 0% -> 100% Loading Bar
            _ProgressLoadingBar(
              progressAnimation: _progressAnimation,
              isDark: isDark,
            ),
            const SizedBox(height: 14),

            // Branding "by Tahseena"
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: const BoxDecoration(
                    color: AppColors.brandMint,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'by Tahseena',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? AppColors.textMutedDark : AppColors.textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape = context.isLandscape;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final logoSize = context.responsiveValue<double>(
      mobile: isLandscape ? 130 : 190,
      tablet: isLandscape ? 180 : 250,
      desktop: 260,
    );

    final taglineSize = context.responsiveValue<double>(
      mobile: isLandscape ? 14 : 16,
      tablet: 18,
      desktop: 19,
    );

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : Colors.white,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        color: isDark ? AppColors.backgroundDark : Colors.white,
        child: SafeArea(
          child: ResponsiveContentContainer(
            maxContentWidth: 700,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: isLandscape
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          SizedBox(height: isLandscape ? 10 : 30),

                          // Center Hero Logo (Pure Transparent, No Circle/Border)
                          Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: isLandscape ? 10 : 40,
                            ),
                            child: Center(
                              child: _buildAnimatedLogo(logoSize),
                            ),
                          ),

                          // Bottom Group: Tagline + Progressive Loading Bar + "by Tahseena"
                          _buildBottomSection(taglineSize, isLandscape, isDark),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A clean progressive loading bar that fills up smoothly from 0% to 100%
class _ProgressLoadingBar extends StatelessWidget {
  final Animation<double> progressAnimation;
  final bool isDark;

  const _ProgressLoadingBar({
    required this.progressAnimation,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      height: 4.5,
      decoration: BoxDecoration(
        color: isDark ? AppColors.borderDark : AppColors.border.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(4.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4.5),
        child: AnimatedBuilder(
          animation: progressAnimation,
          builder: (context, child) {
            return FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progressAnimation.value.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      AppColors.brandOceanic,
                      AppColors.brandTeal,
                      AppColors.brandMint,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(4.5),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.brandMint.withValues(alpha: 0.4),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
