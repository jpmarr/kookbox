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
    if (ref.read(sessionProvider.notifier).becomingDisplay) return;
    signedOut(ref, context, from);
  });
}

void signedOut(WidgetRef ref, BuildContext context, String from) {
  ref.read(sessionProvider.notifier).signedOutByServer();
  context.go(
    Uri(
      path: '/signin',
      queryParameters: {'from': from, 'reason': 'signed-out'},
    ).toString(),
  );
}
