import 'package:material_ui/material_ui.dart';

import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'materials.dart';

const _greyscale = ColorFilter.matrix([
  .5, .4, .1, 0, 0, //
  .3, .6, .1, 0, 0, //
  .3, .4, .3, 0, 0, //
  0, 0, 0, 1, 0, //
]);

Color roleColour(ThemeTokens t, String role) => switch (role) {
  'owner' => t.color(Tk.avatar('amber')),
  'moderator' => t.color(Tk.avatar('pink')),
  'dj' => t.color(Tk.avatar('blue')),
  _ => glassWhite(t, .7),
};

String roleLabel(String role) => role == 'moderator' ? 'mod' : role;

class NeoGelRoleChip extends StatelessWidget {
  const NeoGelRoleChip(this.role, {super.key});

  final String role;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = roleColour(t, role);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: glassWhite(t, .08),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.withValues(alpha: .5)),
      ),
      child: Text(
        roleLabel(role).toUpperCase(),
        style: figtree(9.5, 750, c).copyWith(letterSpacing: .6),
      ),
    );
  }
}

class NeoGelMemberRow extends StatelessWidget {
  const NeoGelMemberRow(this.d, {super.key});

  final MemberRowData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final on = t.color(Tk.onSurface);
    final green = t.color(Tk.avatar('green'));
    final ring = d.online ? green : glassWhite(t, .18);
    final fade = d.online ? 1.0 : .55;
    final avatar = AnimatedContainer(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          if (d.online)
            BoxShadow(
              color: green.withValues(alpha: .55),
              blurRadius: 14,
              spreadRadius: 3,
            ),
          BoxShadow(color: ring, spreadRadius: 4.5),
          BoxShadow(color: t.color(Tk.background), spreadRadius: 2),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          d.online
              ? d.avatar
              : ColorFiltered(colorFilter: _greyscale, child: d.avatar),
          if (d.banLine != null)
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                key: const Key('member-ban-badge'),
                width: 17,
                height: 17,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.color(Tk.danger),
                  border: Border.all(color: t.color(Tk.background), width: 2),
                ),
                child: Text('!', style: figtree(10, 900, on)),
              ),
            ),
        ],
      ),
    );
    final detail = d.banLine ?? d.detail;
    return InkWell(
      onTap: d.onTap,
      onLongPress: d.onMore,
      onSecondaryTap: d.onMore,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: glassWhite(t, .06))),
        ),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedOpacity(
                opacity: fade,
                duration: const Duration(milliseconds: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: figtree(14.5, 750, on),
                          ),
                        ),
                        if (d.role.isNotEmpty) ...[
                          const SizedBox(width: 7),
                          NeoGelRoleChip(d.role),
                        ],
                        if (d.self) ...[
                          const SizedBox(width: 7),
                          Text(
                            'you',
                            style: figtree(11, 650, t.color(Tk.accent)),
                          ),
                        ],
                      ],
                    ),
                    if (detail.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: d.banLine != null
                              ? figtree(12, 600, t.color(Tk.danger))
                              : figtree(
                                  12,
                                  500,
                                  on.withValues(alpha: .62),
                                ).copyWith(fontStyle: FontStyle.italic),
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
