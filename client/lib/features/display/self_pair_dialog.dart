import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../skin/skin.dart';
import '../../state/providers.dart';
import '../../ui/toast_host.dart';
import '../room/handoff_sheet.dart';

/// Whether the session may turn this browser into a display of [roomId].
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
  await _swap(context, ref, roomId, force: false);
}

Future<void> _swap(
  BuildContext context,
  WidgetRef ref,
  String roomId, {
  required bool force,
}) async {
  final session = ref.read(sessionProvider.notifier);
  try {
    await session.becomeDisplay(roomId, force: force);
  } on ApiError catch (e) {
    if (!context.mounted) return;
    if (e.status == 409 && e.body['lastSignIn'] == true) {
      return _confirmLastSignIn(context, ref, roomId);
    }
    showToast(context, ToastData(e.message, kind: ToastKind.error));
    return;
  } catch (e) {
    if (context.mounted) {
      showToast(
        context,
        ToastData(
          "Couldn't turn this browser into a display: $e",
          kind: ToastKind.error,
        ),
      );
    }
    return;
  }
  ref.invalidate(roomProvider(roomId));
  if (context.mounted) context.go('/display');
}

Future<void> _confirmLastSignIn(
  BuildContext context,
  WidgetRef ref,
  String roomId,
) async {
  final session = ref.read(sessionProvider);
  final ways = [
    if (session.canHandoff) 'add another device',
    if (session.passkeys) 'add a passkey',
  ];
  final choice = await showDialog<_LastSignIn>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('self-pair-last-sign-in'),
      title: const Text('This is your only way in'),
      content: Text(
        'No other device or passkey can sign in to your account. Once this '
        'browser becomes a display, you will lose access to it'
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
      await _swap(context, ref, roomId, force: true);
    case null:
      break;
  }
}
