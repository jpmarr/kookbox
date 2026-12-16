import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'state/providers.dart';

Future<void> main() async {
  usePathUrlStrategy();
  final container = ProviderContainer();
  await startSession(container);
  runApp(
    UncontrolledProviderScope(container: container, child: const KookboxApp()),
  );
}

/// Takes any invite token from the address bar and loads the session before the first route.
Future<void> startSession(ProviderContainer container) async {
  container.read(joinTokenProvider);
  try {
    await container.read(sessionProvider.notifier).refresh();
  } catch (_) {}
}

class KookboxApp extends ConsumerWidget {
  const KookboxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'kookbox',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3A7BD5),
          brightness: Brightness.dark,
        ),
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
