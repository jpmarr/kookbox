import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/theme/core_tokens.dart';

import '../../tool/cue_synth.dart';

void main() {
  final cues = synthesiseCues();

  test('there is a sound for every cue choice', () {
    expect(cues.keys.toSet(), cueSounds.toSet());
  });

  for (final MapEntry(:key, :value) in cues.entries) {
    test('$key.wav is current, short and small', () {
      final file = File('assets/sounds/$key.wav');
      expect(file.existsSync(), isTrue, reason: 'run make cue-sounds');
      final bytes = file.readAsBytesSync();
      expect(bytes.length, lessThan(120 * 1024));
      final header = ByteData.sublistView(bytes, 0, 44);
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(header.getUint32(24, Endian.little), cueSampleRate);
      final pcm = Int16List.sublistView(Uint8List.fromList(bytes.sublist(44)));
      expect(pcm.length / cueSampleRate, lessThan(1.6));
      expect(pcm.length, value.length, reason: 'run make cue-sounds');
      for (var i = 0; i < pcm.length; i++) {
        if ((pcm[i] - value[i]).abs() > 1) {
          fail('sample $i differs: run make cue-sounds');
        }
      }
    });
  }

  test('the request jingle is quieter than the event bell', () {
    int peak(Int16List x) => x.fold(0, (m, v) => v.abs() > m ? v.abs() : m);
    expect(peak(cues['jingle']!), lessThan(peak(cues['sleigh-bell']!) * .6));
  });
}
