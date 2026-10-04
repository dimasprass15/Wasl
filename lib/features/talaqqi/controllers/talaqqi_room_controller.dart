import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'talaqqi_room_state.dart';

class TalaqqiRoomController extends Notifier<TalaqqiRoomState> {
  @override
  TalaqqiRoomState build() {
    return TalaqqiRoomState();
  }

  void updateState(TalaqqiRoomState Function(TalaqqiRoomState) updater) {
    state = updater(state);
  }
}

final talaqqiRoomProvider = NotifierProvider<TalaqqiRoomController, TalaqqiRoomState>(() {
  return TalaqqiRoomController();
});
