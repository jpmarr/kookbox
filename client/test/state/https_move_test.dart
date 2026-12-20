import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/main.dart';
import 'package:kookbox_client/platform/browser.dart';

import '../support/fakes.dart';

const name = 'https://abc.kookbox.direct:8443';

FakeBrowser browserAt(String page, {String? https = name, bool up = true}) =>
    FakeBrowser(name: null)
      ..page = Uri.parse(page)
      ..reachableOrigins.addAll([if (up) name])
      ..on('GET /api/me', (_) => ApiResponse(401, {'https': ?https}));

void main() {
  test(
    'a signed-out LAN visit moves to the https name, keeping the link',
    () async {
      for (final link in [
        '/join#t=abc',
        '/handoff#t=xyz',
        '/pair#c=7K3M',
        '/room/main?x=1',
      ]) {
        final b = browserAt('http://192.168.1.5:8080$link');
        expect(await movedToHttps(b), isTrue, reason: link);
        expect(b.navigations, ['$name$link']);
        expect(b.replacedHistory, isTrue);
      }
    },
  );

  test('stays on http when the session lookup fails', () async {
    final b = browserAt('http://192.168.1.5:8080/')
      ..on('GET /api/me', (_) => throw Exception('offline'));
    expect(await movedToHttps(b), isFalse);
  });

  test('stays on http when the name does not answer', () async {
    final b = browserAt('http://192.168.1.5:8080/join#t=abc', up: false);
    expect(await movedToHttps(b), isFalse);
    expect(b.navigations, isEmpty);
  });

  test(
    'stays without a ready name, when signed in, or on this computer',
    () async {
      final noName = browserAt('http://192.168.1.5:8080/', https: null);
      expect(await movedToHttps(noName), isFalse);

      final signedIn = FakeBrowser(name: 'Olive')
        ..page = Uri.parse('http://192.168.1.5:8080/')
        ..reachableOrigins.add(name);
      expect(await movedToHttps(signedIn), isFalse);

      for (final page in [
        'http://localhost:8080/',
        'http://127.0.0.1:8080/',
        'http://[::1]:8080/',
        'https://abc.kookbox.direct:8443/',
      ]) {
        final b = browserAt(page);
        expect(await movedToHttps(b), isFalse, reason: page);
        expect(b.calls, isEmpty, reason: page);
      }
      expect(noName.navigations, isEmpty);
      expect(signedIn.navigations, isEmpty);
    },
  );
}
