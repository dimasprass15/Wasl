import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

class LivekitService {
  static const String defaultLivekitUrl = 'wss://waslapp-q3ms9266.livekit.cloud';
  static const String defaultApiKey = 'API3VTypiDxqVns';
  static const String defaultApiSecret = 'yb4OICnsft1kYuV0N6ObUS49ffysY3U0fiLsb7KXKQIB';

  /// Membuat Access Token JWT untuk LiveKit SFU Room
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
          stopCameraCaptureOnMute: false,
        ),
        defaultAudioCaptureOptions: AudioCaptureOptions(
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
          stopAudioCaptureOnMute: false,
        ),
      ),
    );

    try {
      await room.connect(
        livekitUrl,
        token,
        connectOptions: const ConnectOptions(
          autoSubscribe: true,
          rtcConfiguration: RTCConfiguration(
            iceServers: [
              RTCIceServer(
                urls: [
                  'stun:stun.l.google.com:19302',
                  'stun:stun1.l.google.com:19302',
                  'stun:stun2.l.google.com:19302',
                ],
              ),
            ],
          ),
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
