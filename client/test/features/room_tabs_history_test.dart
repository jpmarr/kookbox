import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart' show Result;
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';

void main() {
  Future<List<({String uri, bool replace})>> room(WidgetTester tester) async {
    final reports = <({String uri, bool replace})>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method == 'routeInformationUpdated') {
        final args = call.arguments as Map;
        reports.add((
          uri: args['uri'] as String,
          replace: args['replace'] as bool,
        ));
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.navigation, null),
    );
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.transports.single.answer = (_) => Result();
    reports.clear();
    return reports;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('switching tabs replaces the history entry', (tester) async {
    final reports = await room(tester);
    for (final (tab, uri) in [
      ('Music', '/room/main?tab=music'),
      ('Users', '/room/main?tab=users'),
      ('Charts', '/room/main?tab=charts'),
      ('Playlist', '/room/main'),
    ]) {
      reports.clear();
      await tap(tester, find.byTooltip(tab).first);
      expect(reports.first.uri, uri);
      expect(reports.map((r) => r.replace), everyElement(isTrue), reason: tab);
    }
  });

  testWidgets('the request button replaces, a filter still pushes', (
    tester,
  ) async {
    final reports = await room(tester);
    await tap(tester, find.byKey(const Key('request')));
    expect(reports.single, (uri: '/room/main?tab=music', replace: true));

    reports.clear();
    await tap(tester, find.byKey(const Key('library-filter')));
    await tap(tester, find.byKey(const Key('filter-recent')));
    expect(reports.single, (
      uri: '/room/main?tab=music&f=recent',
      replace: false,
    ));
  });
}
