import 'package:material_ui/material_ui.dart';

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

const headerTabsInlineWidth = 720.0;
const headerShortHeight = 480.0;
const headerShortMinWidth = 560.0;

class RoomHeader extends StatelessWidget {
  const RoomHeader({
    super.key,
    required this.roomId,
    required this.tabs,
    required this.menu,
    this.name,
    this.avatar,
    this.userId,
    this.onProfile,
  });

  final String roomId;
  final TabBarData tabs;
  final Widget menu;
  final String? name, avatar, userId;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final muted = t.color(Tk.onSurface).withValues(alpha: .65);
    final room = Row(
      children: [
        const Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: Wordmark()),
        ),
        const SizedBox(width: 12),
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: t.color(Tk.avatar('green')),
            boxShadow: [
              BoxShadow(color: t.color(Tk.avatar('green')), blurRadius: 8),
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
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        menu,
        if (name != null)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: _ProfileButton(
              onPressed: onProfile,
              child: AvatarBadge(
                userId: userId,
                avatar: avatar,
                name: name!,
                size: 34,
              ),
            ),
          ),
      ],
    );
    final tabBar = KeyedSubtree(
      key: const Key('view-tabs'),
      child: context.skin.tabBar(context, tabs),
    );
    return IconTheme.merge(
      data: IconThemeData(color: muted, size: 22),
      child: LayoutBuilder(
        builder: (context, box) {
          final short = MediaQuery.sizeOf(context).height < headerShortHeight;
          if (box.maxWidth >= headerTabsInlineWidth ||
              short && box.maxWidth >= headerShortMinWidth) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
              child: Row(
                children: [
                  Expanded(child: room),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                    child: FittedBox(fit: BoxFit.scaleDown, child: tabBar),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(fit: BoxFit.scaleDown, child: actions),
                    ),
                  ),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: room),
                    const SizedBox(width: 8),
                    actions,
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(fit: BoxFit.scaleDown, child: tabBar),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.onPressed, required this.child});

  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Profile settings',
    child: Semantics(
      button: true,
      label: 'Profile settings',
      child: InkWell(
        key: const Key('profile-button'),
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Padding(padding: const EdgeInsets.all(5), child: child),
      ),
    ),
  );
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
