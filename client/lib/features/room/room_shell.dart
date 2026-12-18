import 'package:material_ui/material_ui.dart';

import '../../fx/fx_host.dart';

import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';

export '../../ui/ambient_art.dart';

class Wordmark extends StatelessWidget {
  const Wordmark({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final base = Theme.of(context).textTheme.titleLarge;
    return Semantics(
      label: 'kookbox',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          style: base?.copyWith(fontSize: 21, letterSpacing: -.2),
          children: [
            TextSpan(
              text: 'kook',
              style: TextStyle(
                fontWeight: FontWeight.w400,
                fontVariations: const [FontVariation('wght', 400)],
                color: t.color(Tk.onSurface).withValues(alpha: .72),
              ),
            ),
            TextSpan(
              text: '|',
              style: TextStyle(
                fontWeight: FontWeight.w300,
                fontVariations: const [FontVariation('wght', 300)],
                color: t.color(Tk.accent),
              ),
            ),
            TextSpan(
              text: 'BOX',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontVariations: const [FontVariation('wght', 800)],
                color: t.color(Tk.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RoomHeader extends StatelessWidget {
  const RoomHeader({
    super.key,
    required this.roomId,
    required this.actions,
    this.name,
    this.avatar,
    this.userId,
  });

  final String roomId;
  final String? name, avatar, userId;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final muted = t.color(Tk.onSurface).withValues(alpha: .65);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 4),
      child: IconTheme.merge(
        data: IconThemeData(color: muted, size: 22),
        child: Row(
          children: [
            const Flexible(
              flex: 2,
              child: FittedBox(fit: BoxFit.scaleDown, child: Wordmark()),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: t.color(Tk.avatar('green')),
                      boxShadow: [
                        BoxShadow(
                          color: t.color(Tk.avatar('green')),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      roomId,
                      key: const Key('room-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: muted),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              flex: 4,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...actions,
                    if (name != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, right: 6),
                        child: AvatarBadge(
                          userId: userId,
                          avatar: avatar,
                          name: name!,
                          size: 34,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        letterSpacing: 1.6,
        color: context.tokens.color(Tk.onSurface).withValues(alpha: .5),
      ),
    ),
  );
}

class RoomNavBar extends StatelessWidget {
  const RoomNavBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.onRequest,
  });

  final List<(IconData, String)> tabs;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      child: Row(
        children: [
          Flexible(
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: context.skin.tabBar(
                  context,
                  TabBarData(
                    tabs: tabs,
                    selected: selected,
                    onSelect: onSelect,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          FxAnchor(
            id: 'request',
            child: context.skin.primaryAction(
              context,
              ActionData(
                key: const Key('request'),
                icon: Icons.add,
                label: 'Request a track',
                onPressed: onRequest,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
