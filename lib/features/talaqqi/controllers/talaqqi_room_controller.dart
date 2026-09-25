import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import '../models/halaqoh_model.dart';
import '../models/annotation_model.dart';

class TalaqqiRoomController extends ChangeNotifier {
  // LiveKit Core
  Room? _room;
  Room? get room => _room;

  bool _isConnected = false;
  bool get isConnected => _isConnected;

  // Local Media State
  bool _isMicOn = false;
  bool get isMicOn => _isMicOn;

  bool _isCameraOn = false;
  bool get isCameraOn => _isCameraOn;

  bool _isSpeakerOn = true;
  bool get isSpeakerOn => _isSpeakerOn;

  // Roster / Remote State
  final Map<String, HalaqohParticipant> _roster = {};
  Map<String, HalaqohParticipant> get roster => _roster;

  // Constructor
  TalaqqiRoomController();

  Future<void> connect(String url, String token) async {
    // Basic connection logic to be implemented
  }

  Future<void> disconnect() async {
    await _room?.disconnect();
    _isConnected = false;
    notifyListeners();
  }
}
