import 'dart:js_interop';

@JS('toggleWebPiP')
external void _toggleWebPiP();

void triggerWebPip() {
  _toggleWebPiP();
}
