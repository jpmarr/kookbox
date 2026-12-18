import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'motion/motion_scope.dart';
import 'skin/skin_scope.dart';
import 'state/providers.dart';
import 'ui/toast_host.dart';

Future<void> main() async {
  usePathUrlStrategy();
  LicenseRegistry.addLicense(_fontLicences);
  final container = ProviderContainer();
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
