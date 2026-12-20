import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'motion/motion_scope.dart';
import 'platform/browser.dart';
import 'skin/skin_scope.dart';
import 'state/providers.dart';
import 'ui/toast_host.dart';

Future<void> main() async {
  usePathUrlStrategy();
  LicenseRegistry.addLicense(_fontLicences);
  final container = ProviderContainer();
  if (await movedToHttps(container.read(browserProvider))) return;
  await startSession(container);
  runApp(
    UncontrolledProviderScope(container: container, child: const KookboxApp()),
  );
}

Stream<LicenseEntry> _fontLicences() async* {
  yield LicenseEntryWithLineBreaks(const [
    'Figtree',
  ], await rootBundle.loadString('assets/fonts/Figtree-OFL.txt'));
}

Future<void> startSession(ProviderContainer container) async {
  container
    ..read(joinTokenProvider)
    ..read(pairCodeProvider)
    ..read(fragmentWatcherProvider);
  await container.read(sessionProvider.notifier).start();
}

/// Runs before any link fragment is read, so invite, handoff and pairing links carry over to the https name.
Future<bool> movedToHttps(Browser browser) async {
  final page = browser.base;
  final host = page.host;
  if (page.scheme != 'http' ||
      host == 'localhost' ||
      host == '::1' ||
      host.startsWith('127.')) {
    return false;
  }
  final ApiResponse res;
  try {
    res = await browser.api('GET', '/api/me');
  } catch (_) {
    return false;
  }
  final https = Uri.tryParse(
    res.status == 401 ? res.body['https'] as String? ?? '' : '',
  );
  if (https == null || https.scheme != 'https' || https.host.isEmpty) {
    return false;
  }
  if (!await browser.reachable(https.origin)) return false;
  browser.navigate(
    page
        .replace(scheme: 'https', host: https.host, port: https.port)
        .toString(),
    replace: true,
  );
  return true;
}

class KookboxApp extends ConsumerWidget {
  const KookboxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'kookbox',
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(routerProvider),
      builder: (_, child) => MotionScope(
        child: SkinScope(child: ToastHost(child: child!)),
      ),
    );
  }
}
