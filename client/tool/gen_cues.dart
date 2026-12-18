import 'dart:io';

import 'cue_synth.dart';

void main() {
  final dir = Directory('assets/sounds')..createSync(recursive: true);
  for (final MapEntry(:key, :value) in synthesiseCues().entries) {
    File('${dir.path}/$key.wav').writeAsBytesSync(wav(value));
  }
}
