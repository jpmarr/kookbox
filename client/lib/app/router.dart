import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/display/display_page.dart';
import '../features/room/room_page.dart';
import '../features/signin/join_page.dart';
import '../features/signin/signin_page.dart';
import '../state/providers.dart';

const defaultRoom = 'main';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    redirect: (context, state) {
      final open = {'/signin', '/join'};
      if (open.contains(state.matchedLocation)) return null;
      if (ref.read(sessionProvider).signedIn) return null;
      return Uri(
        path: '/signin',
        queryParameters: {'from': state.uri.toString()},
      ).toString();
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/room/$defaultRoom'),
      GoRoute(
        path: '/room/:id',
        builder: (_, state) => RoomPage(roomId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/display',
        builder: (_, state) {
          final room = state.uri.queryParameters['room'] ?? defaultRoom;
          return DisplayPage(key: ValueKey(room), roomId: room);
        },
      ),
      GoRoute(path: '/join', builder: (_, _) => const JoinPage()),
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
