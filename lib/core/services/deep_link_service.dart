import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'supabase_service.dart';

class DeepLinkService {
  static const String defaultBaseUrl = 'https://wasl-three-bice.vercel.app';

  /// Membuat link undangan kelas pintar (Smart Universal Link)
  static String generateClassLink({
    required String orgId,
    required String classType,
    String? teacherName,
    String? orgName,
  }) {
    final cleanOrgId = orgId.trim();
    final cleanType = classType.trim().toLowerCase();
    final uri = Uri.parse('$defaultBaseUrl/join').replace(
      queryParameters: {
        'org': cleanOrgId,
        'type': cleanType,
        if (teacherName != null && teacherName.trim().isNotEmpty)
          'teacher': teacherName.trim(),
        if (orgName != null && orgName.trim().isNotEmpty)
          'orgName': orgName.trim(),
      },
    );
    return uri.toString();
  }

  /// Mengekstrak parameter kelas jika aplikasi dibuka dari URL / Deep Link
  static Map<String, String>? extractClassLinkParams([Uri? customUri]) {
    final uri = customUri ?? (kIsWeb ? Uri.base : null);
    if (uri == null) return null;

    final queryParams = uri.queryParameters;
    final path = uri.path;

    // Cek apakah URL mengarah ke rute join atau memiliki query param org
    final isJoinPath = path.contains('join') || uri.fragment.contains('join');
    final hasOrgParam = queryParams.containsKey('org') || queryParams.containsKey('orgId');

    if (!isJoinPath && !hasOrgParam) {
      // Coba cek juga query parameter di dalam fragment (misal /#/join?org=...)
      if (uri.hasFragment && uri.fragment.contains('?')) {
        final fragUri = Uri.parse(uri.fragment.startsWith('/') ? uri.fragment : '/${uri.fragment}');
        if (fragUri.queryParameters.containsKey('org') || fragUri.queryParameters.containsKey('orgId')) {
          final org = fragUri.queryParameters['org'] ?? fragUri.queryParameters['orgId'] ?? '';
          final type = fragUri.queryParameters['type'] ?? fragUri.queryParameters['classType'] ?? 'halaqoh';
          final teacher = fragUri.queryParameters['teacher'] ?? fragUri.queryParameters['guruName'] ?? '';
          final orgName = fragUri.queryParameters['orgName'] ?? '';
          return {
            'orgId': org,
            'classType': type.toLowerCase().contains('private') ? 'private' : 'halaqoh',
            'teacherName': teacher,
            'orgName': orgName,
          };
        }
      }
      return null;
    }

    final org = queryParams['org'] ?? queryParams['orgId'] ?? '';
    if (org.isEmpty) return null;

    final type = queryParams['type'] ?? queryParams['classType'] ?? 'halaqoh';
    final teacher = queryParams['teacher'] ?? queryParams['guruName'] ?? '';
    final orgName = queryParams['orgName'] ?? '';

    return {
      'orgId': org,
      'classType': type.toLowerCase().contains('private') ? 'private' : 'halaqoh',
      'teacherName': teacher,
      'orgName': orgName,
    };
  }

  /// Memeriksa apakah perangkat/santri saat ini sudah teraktivasi secara resmi
  static Future<bool> isUserActivated() async {
    final session = await SupabaseService.getLocalUserSession();
    final role = session['role'];
    final orgId = session['orgId'];
    final displayName = session['displayName'];

    return role != null &&
        role.isNotEmpty &&
        orgId != null &&
        orgId.isNotEmpty &&
        displayName != null &&
        displayName.isNotEmpty;
  }

  /// Menyimpan parameter kelas tertunda jika santri belum aktivasi
  static Future<void> savePendingClassJoin(Map<String, String> classData) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wasl_pending_join_orgId', classData['orgId'] ?? '');
    await prefs.setString('wasl_pending_join_classType', classData['classType'] ?? 'halaqoh');
    await prefs.setString('wasl_pending_join_teacherName', classData['teacherName'] ?? '');
    await prefs.setString('wasl_pending_join_orgName', classData['orgName'] ?? '');
  }

  /// Mengambil & membersihkan parameter kelas tertunda setelah aktivasi berhasil
  static Future<Map<String, String>?> getAndClearPendingClassJoin() async {
    final prefs = await SharedPreferences.getInstance();
    final orgId = prefs.getString('wasl_pending_join_orgId');
    if (orgId == null || orgId.isEmpty) return null;

    final classType = prefs.getString('wasl_pending_join_classType') ?? 'halaqoh';
    final teacherName = prefs.getString('wasl_pending_join_teacherName') ?? '';
    final orgName = prefs.getString('wasl_pending_join_orgName') ?? '';

    // Hapus data tertunda setelah diambil
    await prefs.remove('wasl_pending_join_orgId');
    await prefs.remove('wasl_pending_join_classType');
    await prefs.remove('wasl_pending_join_teacherName');
    await prefs.remove('wasl_pending_join_orgName');

    return {
      'orgId': orgId,
      'classType': classType,
      'teacherName': teacherName,
      'orgName': orgName,
    };
  }
}
