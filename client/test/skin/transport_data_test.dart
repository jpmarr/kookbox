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
}
