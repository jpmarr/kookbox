import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart';
import '../../state/toast_prefs.dart';

const _labels = {
  NoticeTopic.request: 'Music is requested',
  NoticeTopic.vote: 'Voting occurs',
  NoticeTopic.skip: 'Music is skipped',
  NoticeTopic.newMusic: 'New music is added',
  NoticeTopic.presence: 'Users connect or disconnect',
};

class ToastPrefsSection extends ConsumerWidget {
  const ToastPrefsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = ref.watch(mutedToastsProvider);
    final prefs = ref.read(mutedToastsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(
          'Popup notifications can be shown when…',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text('On this device', style: Theme.of(context).textTheme.bodySmall),
        for (final t in NoticeTopic.values)
          CheckboxListTile(
            key: Key('toast-pref-${t.name}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(_labels[t]!),
            value: !muted.contains(t),
            onChanged: (v) => prefs.setShown(t, v ?? true),
          ),
      ],
    );
  }
}
