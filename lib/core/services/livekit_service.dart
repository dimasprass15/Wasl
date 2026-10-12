import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

class LivekitService {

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
