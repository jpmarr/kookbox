import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/state/providers.dart';

import '../support/fakes.dart';

void main() {
  test('reloads once per server build in a tab', () {
    final browser = FakeBrowser();
    reloadForBuild(browser, 'b2');
    expect(browser.reloads, 1);
    reloadForBuild(browser, 'b2');
    expect(browser.reloads, 1, reason: 'still stale after reloading: prompt');
    reloadForBuild(browser, 'b3');
    expect(browser.reloads, 2);
  });
}
