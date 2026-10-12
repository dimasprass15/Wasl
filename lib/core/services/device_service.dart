import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class DeviceService {
  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  static const String _prefKeyDeviceId = 'wasl_hardware_device_id';

  /// Mendapatkan Device ID yang unik, konsisten, dan tahan restart
  static Future<String> getUniqueDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? storedId = prefs.getString(_prefKeyDeviceId);

    if (storedId != null && storedId.isNotEmpty) {
      return storedId;
    }

    String generatedId = '';

    try {
      if (kIsWeb) {
        final webInfo = await _deviceInfo.webBrowserInfo;
        final rawFingerprint =
            '${webInfo.userAgent ?? ''}_${webInfo.platform ?? ''}_${webInfo.hardwareConcurrency ?? 0}_${webInfo.vendor ?? ''}';
        final hash = sha256.convert(utf8.encode(rawFingerprint)).toString().substring(0, 16);
        generatedId = 'WEB-$hash';
      } else if (Platform.isAndroid) {
        final androidInfo = await _deviceInfo.androidInfo;
        // Menggunakan kombinasi Android ID & Serial Fingerprint
        generatedId = 'AND-${androidInfo.id}-${androidInfo.model.replaceAll(' ', '_')}';
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfo.iosInfo;
        generatedId = 'IOS-${iosInfo.identifierForVendor ?? const Uuid().v4()}';
      } else if (Platform.isWindows) {
        final winInfo = await _deviceInfo.windowsInfo;
        generatedId = 'WIN-${winInfo.deviceId}';
      } else {
        generatedId = 'DEV-${const Uuid().v4().substring(0, 12)}';
      }
    } catch (e) {
      generatedId = 'GEN-${const Uuid().v4().substring(0, 16)}';
    }

    await prefs.setString(_prefKeyDeviceId, generatedId);
    return generatedId;
  }

  /// Mendapatkan nama model perangkat manusiawi (Contoh: Samsung S23, iPhone 14)
  static Future<String> getDeviceModelName() async {
    if (kIsWeb) {
      return 'Web Browser';
    }
    try {
      if (Platform.isAndroid) {
        final androidInfo = await _deviceInfo.androidInfo;
        return '${androidInfo.brand.toUpperCase()} ${androidInfo.model}';
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfo.iosInfo;
        return iosInfo.utsname.machine;
      } else if (Platform.isWindows) {
        return 'Windows PC';
      }
    } catch (_) {}
    return 'Mobile Device';
  }
}

