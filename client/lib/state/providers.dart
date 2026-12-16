import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../net/room_connection.dart';
import '../platform/browser.dart';
import '../protocol/protocol.dart';

final browserProvider = Provider<Browser>((ref) => createBrowser());

const devNameKey = 'kookbox.devName';
const sessionTimeout = Duration(seconds: 10);

class DevName extends Notifier<String?> {
  @override
  String? build() => ref.read(browserProvider).readSetting(devNameKey);

  Future<void> signIn(String name) async {
    final browser = ref.read(browserProvider);
    final status = await browser.postDevSession(name).timeout(sessionTimeout);
    if (status != 200) throw FormatException('The server rejected "$name"');
    browser.writeSetting(devNameKey, name);
    state = name;
  }

  Future<void> signOut() async {
    final browser = ref.read(browserProvider);
    browser.writeSetting(devNameKey, null);
    state = null;
    try {
      await browser.deleteDevSession().timeout(sessionTimeout);
    } catch (_) {}
  }
}

final devNameProvider = NotifierProvider<DevName, String?>(DevName.new);

class Room extends Notifier<RoomView> {
  Room(this.roomId);

  final String roomId;
  late RoomConnection _conn;

  @override
  RoomView build() {
    final browser = ref.read(browserProvider);
    final base = browser.base;
    final wsUrl = Uri(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      host: base.host,
      port: base.port,
      path: '/ws',
    );
    _conn = RoomConnection(
      roomId: roomId,
      connect: () => browser.connect(wsUrl),
      authenticate: () => _authenticate(browser),
      onChange: (v) => state = v,
      wakeups: browser.wakeups,
    );
    ref.onDispose(_conn.dispose);
    _conn.start();
    return _conn.view;
  }

  // The dev cookie key is per server process, so re-sign before every connect.
  Future<DevAuth> _authenticate(Browser browser) async {
    final name = ref.read(devNameProvider);
    if (name == null || browser.readSetting(devNameKey) != name) {
      return DevAuth.rejected;
    }
    final int status;
    try {
      status = await browser.postDevSession(name).timeout(sessionTimeout);
    } catch (_) {
      return DevAuth.failed;
    }
    if (status == 200) return DevAuth.ok;
    if (status != 400) return DevAuth.failed;
    browser.writeSetting(devNameKey, null);
    return DevAuth.rejected;
  }

  Future<Result> send(Command cmd) => _conn.send(cmd);
}

final roomProvider = NotifierProvider.autoDispose
    .family<Room, RoomView, String>(Room.new);
