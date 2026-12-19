import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../net/room_connection.dart';
import '../../state/providers.dart';

void redirectWhenSignedOut(
  WidgetRef ref,
  BuildContext context,
  String roomId,
  String from,
) {
  ref.listen(roomProvider(roomId).select((v) => v.status), (_, status) {
    if (status != LinkStatus.unauthorized) return;
    final session = ref.read(sessionProvider.notifier);
    if (session.becomingDisplay) return;
    session.signedOutByServer();
    context.go(
      Uri(
        path: '/signin',
        queryParameters: {'from': from, 'reason': 'signed-out'},
      ).toString(),
    );
  });
}
