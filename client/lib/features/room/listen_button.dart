import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import '../display/speaker.dart';

class ListenButton extends StatelessWidget {
  const ListenButton({
    super.key,
    required this.status,
    required this.onStart,
    required this.onStop,
  });

  final ValueListenable<SpeakerStatus> status;
  final VoidCallback? onStart;
  final VoidCallback onStop;

  static const _size = 34.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: status,
    builder: (context, status, _) {
      final on = switch (status) {
        SpeakerStatus.off || SpeakerStatus.blocked => false,
        _ => true,
      };
      final ink = context.tokens.color(Tk.onAccent);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
        child: IconButton(
          key: const Key('listen'),
          tooltip: on ? 'Stop listening' : 'Listen on this device',
          isSelected: on,
          onPressed: on ? onStop : onStart,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(_size),
            minimumSize: Size.zero,
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.headphones),
          selectedIcon: context.skin.litIcon(
            context,
            SizedBox.square(
              dimension: _size,
              child: Center(
                child: Icon(
                  Icons.headphones,
                  size: 20,
                  color: status == SpeakerStatus.playing
                      ? ink
                      : ink.withValues(alpha: .45),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
