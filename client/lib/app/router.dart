import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/admin/admin_page.dart';
import '../features/display/display_page.dart';
import '../features/handoff/handoff_page.dart';
import '../features/fx_demo/fx_demo_page.dart';
import '../features/motion_demo/motion_demo_page.dart';
import '../features/skins_demo/skins_demo_page.dart';
import '../features/pair/pair_page.dart';
import '../features/room/room_page.dart';
import '../features/signin/join_page.dart';
import '../features/signin/signin_page.dart';
import '../state/providers.dart';

const defaultRoom = 'main';

const demosEnabled = kDebugMode || bool.fromEnvironment('KOOKBOX_DEMOS');

const _openRoutes = {
  '/signin',
  '/join',
  '/display',
  '/handoff',
  '/motion',
  '/skins',
  '/fx',
};

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    redirect: (context, state) {
      final location = state.matchedLocation;
      if (_openRoutes.contains(location)) return null;
      final session = ref.read(sessionProvider);
      if (session.isDisplay) return '/display';
      if (session.signedIn) return null;
      final room = state.pathParameters['id'];
      if (room != null && session.wasDenied(room)) return null;
      return Uri(
        path: '/signin',
        queryParameters: {'from': state.uri.toString()},
      ).toString();
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, state) {
          final session = ref.read(sessionProvider);
          final room = session.rooms.isEmpty
              ? (session.pending.firstOrNull ?? defaultRoom)
              : session.homeRoom(defaultRoom)!;
          // Spotify's link callback lands on / with its result.
          final spotify = state.uri.queryParameters['spotify'];
          if (spotify != null) {
            return Uri(
              path: '/admin/${Uri.encodeComponent(room)}',
              queryParameters: {
                'section': AdminSection.spotifyAccount.name,
                'spotify': spotify,
              },
            ).toString();
          }
          return '/room/${Uri.encodeComponent(room)}';
        },
      ),
      GoRoute(
        path: '/room/:id',
        builder: (_, state) => RoomPage(
          roomId: state.pathParameters['id']!,
          query: state.uri.queryParameters,
        ),
      ),
      GoRoute(
        path: '/admin/:id',
        onExit: (context, _) => confirmLeavingAdmin(context),
        pageBuilder: (_, state) {
          final id = state.pathParameters['id']!;
          final q = state.uri.queryParameters;
          return MaterialPage(
            key: ValueKey('admin:$id'),
            child: AdminPage(
              roomId: id,
              section: AdminSection.parse(q['section'] ?? q['tab']),
              spotifyResult: q['spotify'],
            ),
          );
        },
      ),
      GoRoute(
        path: '/display',
        builder: (_, state) =>
            DisplayPage(room: state.uri.queryParameters['room']),
      ),
      if (demosEnabled) ...[
        GoRoute(path: '/motion', builder: (_, _) => const MotionDemoPage()),
        GoRoute(path: '/skins', builder: (_, _) => const SkinsDemoPage()),
        GoRoute(path: '/fx', builder: (_, _) => const FxDemoPage()),
      ],
      GoRoute(path: '/pair', builder: (_, _) => const PairPage()),
      GoRoute(
        path: '/join',
        redirect: (_, _) {
          final token = ref.read(joinTokenProvider);
          final pending = ref.read(sessionProvider).pending;
          if ((token == null || token.isEmpty) && pending.isNotEmpty) {
            return '/room/${Uri.encodeComponent(pending.first)}';
          }
          return null;
        },
        builder: (_, _) => const JoinPage(),
      ),
      GoRoute(path: '/handoff', builder: (_, _) => const HandoffPage()),
      GoRoute(
        path: '/signin',
        builder: (_, state) => SignInPage(
          from: state.uri.queryParameters['from'],
          reason: state.uri.queryParameters['reason'],
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
