import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

const _route = 'GET /api/rooms/main/speaker';
const _put = 'PUT /api/rooms/main/speaker';

Map<String, Object?> _speaker(
  String name,
  String state, {
  bool chosen = false,
  bool pair = false,
  int size = 1,
  String? room,
}) => {
  'uuid': name,
  'name': name,
  'state': state,
  'chosen': chosen,
  'pair': pair,
  'size': size,
  'room': ?room,
};

void main() {
  Future<FakeBrowser> open(
    WidgetTester tester,
    Map<String, Object?> Function() answer,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final browser = await pumpApp(
      tester,
      at: '/admin/main?section=speaker',
      setUp: (b) {
        b
          ..serverOwner = true
          ..on(_route, (_) => ApiResponse(200, answer()))
          ..on('$_route?look=1', (_) => ApiResponse(200, answer()))
          ..on(_put, (_) => const ApiResponse(204));
      },
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await goLive(tester, browser.transports.single);
    await tester.pump(const Duration(milliseconds: 500));
    return browser;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder row(String uuid) => find.byKey(Key('speaker-$uuid'));
  bool selected(WidgetTester tester, String uuid) =>
      tester.widget<RadioListTile<String>>(row(uuid)).selected;

  testWidgets('lists the speakers and moves the room to the one tapped', (
    tester,
  ) async {
    var chosen = '';
    final browser = await open(
      tester,
      () => {
        'speakers': [
          _speaker(
            'Dining Room',
            chosen == 'Dining Room' ? 'playing' : 'free',
            chosen: chosen == 'Dining Room',
            pair: true,
          ),
          _speaker('Bedroom + Office', 'busy', size: 2),
          _speaker('Living Room', 'tv'),
          _speaker('Kitchen Move', 'busy', room: 'Garage'),
        ],
      },
    );
    expect(selected(tester, ''), isTrue);
    expect(find.text('Stereo pair · Free'), findsOneWidget);
    expect(find.text('Group of 2 · playing something else'), findsOneWidget);
    expect(find.text('TV sound'), findsOneWidget);
    expect(find.text('Busy'), findsNWidgets(2));
    expect(find.text('Chosen for Garage'), findsOneWidget);

    await tester.tap(row('Kitchen Move'));
    await settle(tester);
    expect(browser.count(_put), 0);

    chosen = 'Dining Room';
    await tester.tap(row('Dining Room'));
    await settle(tester);
    expect(browser.bodies[_put]!.single, {'uuid': 'Dining Room'});
    expect(selected(tester, 'Dining Room'), isTrue);
    expect(find.text('Playing this room'), findsOneWidget);

    await tester.tap(find.byKey(const Key('speaker-look')));
    await settle(tester);
    expect(browser.count('$_route?look=1'), 1);
  });

  testWidgets('tapping the chosen speaker takes it back', (tester) async {
    final browser = await open(
      tester,
      () => {
        'speakers': [_speaker('Kitchen Move', 'busy', chosen: true)],
      },
    );
    expect(
      find.text('Playing something else. Tap to take it back.'),
      findsOneWidget,
    );
    await tester.tap(row('Kitchen Move'));
    await settle(tester);
    expect(browser.bodies[_put]!.single, {'uuid': 'Kitchen Move'});
  });

  testWidgets('a refused choice says why and keeps the list', (tester) async {
    final browser = await open(
      tester,
      () => {
        'speakers': [_speaker('Kitchen Move', 'free')],
      },
    );
    browser.on(_put, (_) => const ApiResponse(409, {'error': 'look again'}));
    await tester.tap(row('Kitchen Move'));
    await settle(tester);
    expect(find.byKey(const Key('speaker-error')), findsOneWidget);
    expect(selected(tester, ''), isTrue);
  });

  testWidgets('names a chosen speaker that is gone', (tester) async {
    await open(tester, () => {'missing': 'Kitchen Move', 'speakers': []});
    expect(selected(tester, 'missing'), isTrue);
    expect(find.text('Not found'), findsOneWidget);
    expect(find.byKey(const Key('speaker-none-found')), findsOneWidget);
  });

  testWidgets('a speaker set on the server cannot be changed', (tester) async {
    final browser = await open(
      tester,
      () => {
        'fixed': true,
        'speakers': [
          _speaker('Dining Room', 'paused', chosen: true),
          _speaker('Kitchen Move', 'free'),
        ],
      },
    );
    expect(find.byKey(const Key('speaker-fixed')), findsOneWidget);
    expect(find.textContaining('Pause and play the room'), findsOneWidget);
    await tester.tap(row('Kitchen Move'));
    await settle(tester);
    expect(browser.count(_put), 0);
  });

  testWidgets('says what the server is missing', (tester) async {
    await open(tester, () => {'problem': 'Set KOOKBOX_LAN_IP'});
    expect(find.text('Set KOOKBOX_LAN_IP'), findsOneWidget);
    expect(row(''), findsNothing);
  });
}
