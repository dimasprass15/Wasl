import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode {
  autoTime, // Otomatis berubah sesuai waktu (06:00 - 18:00 Light, 18:00 - 06:00 Dark)
  light,    // Selalu Light Mode
  dark,     // Selalu Dark Mode
  system,   // Mengikuti pengaturan OS HP
}

class ThemeController {
  static const String _prefKey = 'wasl_theme_mode_preference';

  static final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);
  static AppThemeMode _currentAppThemeMode = AppThemeMode.autoTime;
  static Timer? _timeWatcherTimer;

  static AppThemeMode get currentAppThemeMode => _currentAppThemeMode;
  static bool get isDarkMode => themeModeNotifier.value == ThemeMode.dark;

  /// Inisialisasi tema saat aplikasi startup
  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final savedModeStr = prefs.getString(_prefKey) ?? 'auto_time';

    switch (savedModeStr) {
      case 'light':
        _currentAppThemeMode = AppThemeMode.light;
        break;
      case 'dark':
        _currentAppThemeMode = AppThemeMode.dark;
        break;
      case 'system':
        _currentAppThemeMode = AppThemeMode.system;
        break;
      case 'autoTime':
      case 'auto_time':
      default:
        _currentAppThemeMode = AppThemeMode.autoTime;
        break;
    }

    _applyTheme();
    _startTimeWatcher();
  }

  /// Mengubah mode tema secara manual
  static Future<void> setThemeMode(AppThemeMode mode) async {
    _currentAppThemeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, mode.name);

    _applyTheme();
  }

  /// Toggle cepat Light <-> Dark
  static Future<void> toggleLightDark() async {
    if (_currentAppThemeMode == AppThemeMode.dark) {
      await setThemeMode(AppThemeMode.light);
    } else {
      await setThemeMode(AppThemeMode.dark);
    }
  }

  /// Menerapkan tema berdasarkan aturan aktif
  static void _applyTheme() {
    switch (_currentAppThemeMode) {
      case AppThemeMode.light:
        themeModeNotifier.value = ThemeMode.light;
        break;
      case AppThemeMode.dark:
        themeModeNotifier.value = ThemeMode.dark;
        break;
      case AppThemeMode.system:
        themeModeNotifier.value = ThemeMode.system;
        break;
      case AppThemeMode.autoTime:
        // Cek jam lokal saat ini: Siang (06:00 - 17:59) -> Light, Malam (18:00 - 05:59) -> Dark
        final currentHour = DateTime.now().hour;
        final isDaytime = currentHour >= 6 && currentHour < 18;
        themeModeNotifier.value = isDaytime ? ThemeMode.light : ThemeMode.dark;
        break;
    }
  }

  /// Watcher untuk mengecek perubahan waktu setiap menit (agar mulus beralih siang/malam)
  static void _startTimeWatcher() {
    _timeWatcherTimer?.cancel();
    _timeWatcherTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (_currentAppThemeMode == AppThemeMode.autoTime) {
        _applyTheme();
      }
    });
  }

  static void dispose() {
    _timeWatcherTimer?.cancel();
  }
}
