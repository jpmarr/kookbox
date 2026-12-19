import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../skin/skin.dart';
import '../../state/providers.dart';
import '../../ui/toast_host.dart';
import '../room/handoff_sheet.dart';
import '../signin/signed_out.dart';

bool maySelfPair(SessionState session, String roomId) {
  final room = session.room(roomId);
  return room != null &&
      room.permissions.contains('invite') &&
      room.canGrantListener;
}

enum _LastSignIn { addDevice, anyway }

Future<void> turnIntoDisplay(
  BuildContext context,
  WidgetRef ref,
  String roomId,
  String roomName,
) async {
  final as = ref.read(sessionProvider).userId;
  if (as == null || ref.read(sessionProvider.notifier).becomingDisplay) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('self-pair-confirm'),
      title: const Text('Turn this browser into a display?'),
      content: Text(
        'This signs you out on this browser and leaves a read-only display '
        'for $roomName. To manage the room again, sign in on another device '
        'or with a passkey.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('self-pair-go'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Turn into display'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await _swap(context, ref, roomId, as, force: false);
}

Future<void> _swap(
  BuildContext context,
  WidgetRef ref,
  String roomId,
  String as, {
  required bool force,
}) async {
  final session = ref.read(sessionProvider.notifier);
  try {
    await session.becomeDisplay(roomId, as: as, force: force);
  } on ApiError catch (e) {
    if (!context.mounted) return;
    if (e.status == 409 && e.body['lastSignIn'] == true) {
      return _confirmLastSignIn(
        context,
        ref,
        roomId,
        as,
        unconfirmedPasskeys: e.body['unconfirmedPasskeys'] == true,
      );
    }
    _failed(context, ref, roomId, e.message);
    return;
  } on StateError {
    return;
  } catch (e) {
    if (context.mounted) {
      _failed(
        context,
        ref,
        roomId,
        "Couldn't turn this browser into a display: $e",
      );
    }
    return;
  }
  if (!context.mounted) return;
  ref.invalidate(roomProvider(roomId));
  context.go('/display');
}

void _failed(
  BuildContext context,
  WidgetRef ref,
  String roomId,
  String message,
) {
  if (ref.read(roomProvider(roomId)).status == LinkStatus.unauthorized) {
    signedOut(ref, context, '/room/$roomId');
    return;
  }
  showToast(context, ToastData(message, kind: ToastKind.error));
}

Future<void> _confirmLastSignIn(
  BuildContext context,
  WidgetRef ref,
  String roomId,
  String as, {
  bool unconfirmedPasskeys = false,
}) async {
  final session = ref.read(sessionProvider);
  final ways = [
    if (session.canHandoff) 'add another device',
    if (session.passkeys && ref.read(browserProvider).passkeysSupported)
      'add a passkey',
  ];
  final choice = await showDialog<_LastSignIn>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('self-pair-last-sign-in'),
      title: const Text('This is your only way in'),
      content: Text(
        '${unconfirmedPasskeys ? "No other device can sign in to your account, and your passkeys haven't signed in at this address yet. If they don't work here, you" : 'No other device or passkey can sign in to your account. You'} '
        'will lose access to your account once this browser becomes a display'
        '${ways.isEmpty ? '' : ' unless you ${ways.join(' or ')} first'}.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('self-pair-anyway'),
          onPressed: () => Navigator.pop(context, _LastSignIn.anyway),
          child: const Text('Turn into display anyway'),
        ),
        if (session.canHandoff)
          FilledButton(
            key: const Key('self-pair-add-device'),
            onPressed: () => Navigator.pop(context, _LastSignIn.addDevice),
            child: const Text('Add another device'),
          ),
      ],
    ),
  );
  if (!context.mounted) return;
  switch (choice) {
    case _LastSignIn.addDevice:
      await showHandoff(context);
    case _LastSignIn.anyway:
      await _swap(context, ref, roomId, as, force: true);
    case null:
      break;
  }
}
