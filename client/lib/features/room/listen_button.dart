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
  final VoidCallback onStart, onStop;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: status,
    builder: (context, status, _) {
      final on = switch (status) {
        SpeakerStatus.off || SpeakerStatus.blocked => false,
        _ => true,
      };
      final ink = context.tokens.color(Tk.onAccent);
      return IconButton(
        key: const Key('listen'),
        tooltip: on ? 'Stop listening' : 'Listen on this device',
        isSelected: on,
        onPressed: on ? onStop : onStart,
        style: IconButton.styleFrom(
          fixedSize: const Size(36, 40),
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: const Icon(Icons.headphones),
        selectedIcon: context.skin.litIcon(
          context,
          SizedBox.square(
            dimension: 34,
            child: Center(
              child: status == SpeakerStatus.playing
                  ? Icon(Icons.headphones, size: 20, color: ink)
                  : SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    ),
            ),
          ),
        ),
      );
    },
  );
}
