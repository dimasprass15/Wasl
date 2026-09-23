import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'supabase_service.dart';

class LivekitService {
  static const String defaultLivekitUrl = 'wss://waslapp-q3ms9266.livekit.cloud';
  static const String defaultApiKey = 'API3VTypiDxqVns';
  static const String defaultApiSecret = 'yb4OICnsft1kYuV0N6ObUS49ffysY3U0fiLsb7KXKQIB';

  /// Mendapatkan Access Token JWT untuk LiveKit SFU Room
  /// Prioritas 1: Minta token aman dari Supabase Backend RPC (ApiSecret tidak terekspos di client)
  /// Prioritas 2: Gunakan direct token jika disediakan oleh server routing
  /// Prioritas 3: Fallback ke token signer lokal (Mode Offline / Dev Fallback)
  static Future<String> getAccessToken({
    required String roomName,
    required String participantIdentity,
    required String participantName,
    String? orgId,
    String? directToken,
    String? apiKey,
    String? apiSecret,
    int ttlSeconds = 86400,
  }) async {
    // 1. Direct token yang sudah siap pakai
    if (directToken != null && directToken.isNotEmpty) {
      return directToken;
    }

    // 2. Minta dari backend Supabase secara aman
    try {
      final backendToken = await SupabaseService.fetchLivekitToken(
        roomName: roomName,
        participantIdentity: participantIdentity,
        participantName: participantName,
        orgId: orgId,
      );
      if (backendToken != null && backendToken.isNotEmpty) {
        debugPrint('[LiveKit SFU] Token otentikasi aman diterima dari backend.');
        return backendToken;
      }
    } catch (e) {
      debugPrint('[LiveKit SFU] Fallback backend token: $e');
    }

    // 3. Fallback Offline / Local Node Signer
    return generateAccessToken(
      roomName: roomName,
      participantIdentity: participantIdentity,
      participantName: participantName,
      apiKey: apiKey,
      apiSecret: apiSecret,
      ttlSeconds: ttlSeconds,
    );
  }

  /// Membuat Access Token JWT untuk LiveKit SFU Room (Offline/Fallback)
  static String generateAccessToken({
    required String roomName,
    required String participantIdentity,
    required String participantName,
    String? apiKey,
    String? apiSecret,
    int ttlSeconds = 86400,
  }) {
    final key = apiKey ?? defaultApiKey;
    final secret = apiSecret ?? defaultApiSecret;

    final header = {
      'alg': 'HS256',
      'typ': 'JWT',
    };

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final payload = {
      'exp': now + ttlSeconds,
      'nbf': now - 60, // 60-second leeway to accommodate client device clock skew
      'iss': key,
      'sub': participantIdentity,
      'name': participantName,
      'video': {
        'room': roomName,
        'roomJoin': true,
        'canPublish': true,
        'canSubscribe': true,
        'canPublishData': true,
      },
    };

    final headerBase64 = _base64UrlEncode(utf8.encode(jsonEncode(header)));
    final payloadBase64 = _base64UrlEncode(utf8.encode(jsonEncode(payload)));
    final dataToSign = '$headerBase64.$payloadBase64';

    final hmac = Hmac(sha256, utf8.encode(secret));
    final signature = hmac.convert(utf8.encode(dataToSign));
    final signatureBase64 = _base64UrlEncode(signature.bytes);

    return '$dataToSign.$signatureBase64';
  }

  static String _base64UrlEncode(List<int> bytes) {
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Membuat koneksi Room LiveKit
  static Future<Room> connectToRoom({
    required String livekitUrl,
    required String token,
  }) async {
    final room = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: !kIsWeb, // Nonaktifkan di Web untuk mencegah LiveKit SFU mem-pause track saat fluktuasi bandwidth
        dynacast: !kIsWeb,       // Nonaktifkan di Web agar bitrate video stabil lintas jaringan
        defaultCameraCaptureOptions: CameraCaptureOptions(
          maxFrameRate: 30,
          cameraPosition: CameraPosition.front,
        ),
        defaultAudioCaptureOptions: AudioCaptureOptions(
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
        ),
      ),
    );

    try {
      await room.connect(
        livekitUrl,
        token,
        connectOptions: const ConnectOptions(
          autoSubscribe: true,
        ),
      );
      debugPrint('[LiveKit SFU] Berhasil terkoneksi ke room: ${room.name}');
    } catch (e) {
      debugPrint('[LiveKit SFU] Gagal koneksi room: $e');
      rethrow;
    }

    return room;
  }
}
