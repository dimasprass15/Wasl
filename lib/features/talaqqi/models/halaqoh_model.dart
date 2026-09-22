import 'package:livekit_client/livekit_client.dart';

class HalaqohParticipant {
  final String id;
  String name;
  final DateTime joinedAt;
  bool isHandRaised;
  bool isMicOn;
  bool isCameraOn;
  bool isSpotlighted;
  bool isOnline;
  ConnectionQuality connectionQuality;

  HalaqohParticipant({
    required this.id,
    required this.name,
    required this.joinedAt,
    this.isHandRaised = false,
    this.isMicOn = false,
    this.isCameraOn = false,
    this.isSpotlighted = false,
    this.isOnline = true,
    this.connectionQuality = ConnectionQuality.unknown,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'joined_at': joinedAt.toIso8601String(),
        'is_hand_raised': isHandRaised,
        'is_mic_on': isMicOn,
        'is_camera_on': isCameraOn,
        'is_spotlighted': isSpotlighted,
        'is_online': isOnline,
      };

  factory HalaqohParticipant.fromJson(Map<String, dynamic> json) {
    return HalaqohParticipant(
      id: json['id'] as String? ?? json['name'] as String? ?? 'santri',
      name: json['name'] as String? ?? 'Santri',
      joinedAt: json['joined_at'] != null
          ? DateTime.tryParse(json['joined_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      isHandRaised: json['is_hand_raised'] == true || json['hand_raised'] == true,
      isMicOn: json['is_mic_on'] == true || json['student_mic_on'] == true,
      isCameraOn: json['is_camera_on'] == true || json['student_camera_on'] == true,
      isSpotlighted: json['is_spotlighted'] == true,
      isOnline: json['is_online'] != false,
    );
  }
}
