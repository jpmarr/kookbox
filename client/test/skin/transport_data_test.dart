import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/skin.dart';

void main() {
  test('the pause status names the pauser, or "you" for the listener', () {
    const jim = ActorData(name: 'Jim', userId: 'u:jim');
    expect(
      const TransportData(
        paused: true,
        pausedBy: jim,
        pausedBySelf: true,
      ).status,
      'Paused by you',
    );
    expect(
      const TransportData(paused: true, pausedBy: jim).status,
      'Paused by Jim',
    );
    expect(const TransportData(paused: true).status, 'Paused');
    expect(const TransportData(paused: false, pausedBy: jim).status, isNull);
  });

  test('skip is a control of its own, enabled only when ready and live', () {
    void skip() {}
    expect(const TransportData(paused: false).hasControls, isFalse);
    expect(TransportData(paused: false, onSkip: skip).hasControls, isTrue);
    expect(TransportData(paused: false, onSkip: skip).canSkip, isFalse);
    expect(
      TransportData(paused: false, onSkip: skip, skipReady: true).canSkip,
      isTrue,
    );
    expect(
      TransportData(
        paused: false,
        onSkip: skip,
        skipReady: true,
        live: false,
      ).canSkip,
      isFalse,
    );
    expect(
      const TransportData(paused: false, skipReady: true).canSkip,
      isFalse,
    );
  });
}
