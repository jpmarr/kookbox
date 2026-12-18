import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/notices.dart';
import 'providers.dart';

const toastPrefsSetting = 'kookbox.toasts.muted';

class MutedToasts extends Notifier<Set<NoticeTopic>> {
  @override
  Set<NoticeTopic> build() => _stored() ?? const {};

  Set<NoticeTopic>? _stored() {
    final String? raw;
    try {
      raw = ref.read(browserProvider).readSetting(toastPrefsSetting);
    } catch (_) {
      return null;
    }
    final names = (raw ?? '').split(',');
    return {
      for (final t in NoticeTopic.values)
        if (names.contains(t.name)) t,
    };
  }

  void setShown(NoticeTopic topic, bool shown) {
    final next = {...(_stored() ?? state)};
    shown ? next.remove(topic) : next.add(topic);
    state = next;
    try {
      ref
          .read(browserProvider)
          .writeSetting(
            toastPrefsSetting,
            next.isEmpty
                ? null
                : [
                    for (final t in NoticeTopic.values)
                      if (next.contains(t)) t.name,
                  ].join(','),
          );
    } catch (_) {}
  }
}

final mutedToastsProvider = NotifierProvider<MutedToasts, Set<NoticeTopic>>(
  MutedToasts.new,
);
