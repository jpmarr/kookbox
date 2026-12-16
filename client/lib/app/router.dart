import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/display/display_page.dart';
import '../features/room/room_page.dart';
import '../features/signin/signin_page.dart';
import '../state/providers.dart';

const defaultRoom = 'main';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    redirect: (context, state) {
      if (state.matchedLocation == '/signin') return null;
      if (ref.read(devNameProvider) != null) return null;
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
      GoRoute(
        path: '/signin',
        builder: (_, state) =>
            SignInPage(from: state.uri.queryParameters['from']),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
