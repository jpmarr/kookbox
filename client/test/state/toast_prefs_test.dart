import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/notices.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:kookbox_client/state/toast_prefs.dart';

import '../support/fakes.dart';

void main() {
  (ProviderContainer, FakeBrowser) prefs([String? stored]) {
    final browser = FakeBrowser();
    if (stored != null) browser.settings[toastPrefsSetting] = stored;
    final c = ProviderContainer(
      overrides: [browserProvider.overrideWithValue(browser)],
    );
    addTearDown(c.dispose);
    return (c, browser);
  }

  test('reads the stored topics and ignores unknown names', () {
    final (c, _) = prefs('presence,bogus,skip');
    expect(c.read(mutedToastsProvider), {
      NoticeTopic.presence,
      NoticeTopic.skip,
    });
  });

  test('a change keeps what another tab stored meanwhile', () {
    final (c, browser) = prefs();
    expect(c.read(mutedToastsProvider), isEmpty);
    browser.settings[toastPrefsSetting] = 'presence';
    c.read(mutedToastsProvider.notifier).setShown(NoticeTopic.skip, false);
    expect(c.read(mutedToastsProvider), {
      NoticeTopic.skip,
      NoticeTopic.presence,
    });
    expect(browser.settings[toastPrefsSetting], 'skip,presence');
  });

  test('without storage, changes still apply for this session', () {
    final (c, browser) = prefs();
    browser.storageFails = true;
    final muted = c.read(mutedToastsProvider.notifier);
    muted.setShown(NoticeTopic.vote, false);
    muted.setShown(NoticeTopic.request, false);
    expect(c.read(mutedToastsProvider), {
      NoticeTopic.vote,
      NoticeTopic.request,
    });
  });
}
