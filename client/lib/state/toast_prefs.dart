import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/notices.dart';
import 'providers.dart';

const toastPrefsSetting = 'kookbox.toasts.muted';

/// The topics whose toasts this device hides.
class ToastPrefs extends Notifier<Set<NoticeTopic>> {
  @override
  Set<NoticeTopic> build() {
    final String? raw;
    try {
      raw = ref.read(browserProvider).readSetting(toastPrefsSetting);
    } catch (_) {
      return const {};
    }
    final names = (raw ?? '').split(',');
    return {
      for (final t in NoticeTopic.values)
        if (names.contains(t.name)) t,
    };
  }

  void setShown(NoticeTopic topic, bool shown) {
    final next = {...state};
    shown ? next.remove(topic) : next.add(topic);
    if (next.length == state.length) return;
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

final toastPrefsProvider = NotifierProvider<ToastPrefs, Set<NoticeTopic>>(
  ToastPrefs.new,
);
