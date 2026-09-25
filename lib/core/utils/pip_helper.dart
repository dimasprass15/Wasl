import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_background/flutter_background.dart';
import 'package:simple_pip_mode/simple_pip.dart';
import 'package:window_manager/window_manager.dart';
import 'pip_web/pip_web.dart';

/// Helper utility for managing Picture-in-Picture (PiP) and Floating Window modes
/// across Android, Desktop, and Web (Web will be handled in Phase 2).
class PipHelper {
  
  /// Setup Auto PiP for Android (API 31+) if supported.
  /// Memanggil ini akan membuat aplikasi otomatis masuk PiP saat user menekan tombol Home.
  static Future<void> setupAutoPip({List<int> aspectRatio = const [16, 9]}) async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        bool isPipAvailable = await SimplePip.isPipAvailable;
        if (isPipAvailable) {
          final simplePip = SimplePip();
          await simplePip.setAutoPipMode(aspectRatio: (aspectRatio[0], aspectRatio[1]));
        }
      } catch (e) {
        debugPrint("Auto PiP setup failed: $e");
      }
    }
  }

  /// Initializes Android background service to keep audio/webRTC alive when screen is off
  static Future<void> setupBackgroundService() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final hasPermissions = await FlutterBackground.hasPermissions;
        if (!hasPermissions) {
          debugPrint("No background permissions");
        }
        
        const androidConfig = FlutterBackgroundAndroidConfig(
          notificationTitle: "Wasl Sedang Berjalan",
          notificationText: "Koneksi Talaqqi aktif di latar belakang.",
          notificationImportance: AndroidNotificationImportance.normal,
          notificationIcon: AndroidResource(name: 'ic_launcher', defType: 'mipmap'), 
        );
        bool initialized = await FlutterBackground.initialize(androidConfig: androidConfig);
        if (initialized) {
          await FlutterBackground.enableBackgroundExecution();
        }
      } catch (e) {
        debugPrint("Background service setup failed: $e");
      }
    }
  }

  /// Stops the background service
  static Future<void> stopBackgroundService() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        if (FlutterBackground.isBackgroundExecutionEnabled) {
          await FlutterBackground.disableBackgroundExecution();
        }
      } catch (e) {
        debugPrint("Background service stop failed: $e");
      }
    }
  }

  /// Triggers PiP Mode manually (e.g. from a button)
  static Future<void> enterPipMode({
    int width = 340,
    int height = 220,
    List<int> aspectRatio = const [16, 9],
  }) async {
    if (kIsWeb) {
      triggerWebPip();
      return;
    }

    if (Platform.isAndroid) {
      try {
        final isPipAvailable = await SimplePip.isPipAvailable;
        if (isPipAvailable) {
          final simplePip = SimplePip();
          await simplePip.enterPipMode(aspectRatio: (aspectRatio[0], aspectRatio[1]));
        }
      } catch (e) {
        debugPrint("Error entering Android PiP: $e");
      }
    } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      try {
        // Desktop Floating Window Logic
        await windowManager.setAlwaysOnTop(true);
        await windowManager.setSize(Size(width.toDouble(), height.toDouble()));
        await windowManager.setAlignment(Alignment.bottomRight);
      } catch (e) {
        debugPrint("Error entering Desktop PiP: $e");
      }
    }
  }

  /// Restores normal mode for Desktop (Android restores natively via OS UI)
  static Future<void> exitPipMode({
    int width = 1200,
    int height = 800,
  }) async {
    if (kIsWeb) {
      triggerWebPip();
      return;
    }

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      try {
        await windowManager.setAlwaysOnTop(false);
        await windowManager.setSize(Size(width.toDouble(), height.toDouble()));
        await windowManager.setAlignment(Alignment.center);
      } catch (e) {
        debugPrint("Error exiting Desktop PiP: $e");
      }
    }
  }
}
