import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../protocol/protocol.dart';
import '../skin/common.dart';
import '../skin/skin.dart';
import '../skin/skin_scope.dart';
import '../theme/core_tokens.dart';
import '../theme/retrying_image.dart';
import '../theme/tokens.dart';
import 'track_info.dart';

const avatarIcons = <String, IconData>{
  'music_note': Icons.music_note,
  'headphones': Icons.headphones,
  'album': Icons.album,
  'piano': Icons.piano,
  'mic': Icons.mic,
  'radio': Icons.radio,
  'speaker': Icons.speaker,
  'queue_music': Icons.queue_music,
  'star': Icons.star,
  'favorite': Icons.favorite,
  'bolt': Icons.bolt,
  'local_fire_department': Icons.local_fire_department,
  'pets': Icons.pets,
  'rocket_launch': Icons.rocket_launch,
  'nightlife': Icons.nightlife,
  'celebration': Icons.celebration,
};

const avatarColours = avatarColourNames;

const _picturePrefix = 'pic:';

ImageProvider pictureImage(String hash) =>
    RetryingNetworkImage('/avatar/$hash');

class Avatar {
  const Avatar(this.icon, this.colour);

  static Avatar? parse(String? key) {
    if (key != null && key.startsWith(_picturePrefix)) {
      final rest = key.substring(_picturePrefix.length);
      final at = rest.indexOf(':');
      key = at < 0 ? null : rest.substring(at + 1);
    }
    final parts = key?.split(':');
    if (parts == null || parts.length != 2) return null;
    if (!avatarIcons.containsKey(parts[0])) return null;
    if (!avatarColours.contains(parts[1])) return null;
    return Avatar(parts[0], parts[1]);
  }

  static Avatar random([Random? random]) {
    final r = random ?? Random();
    return Avatar(
      avatarIcons.keys.elementAt(r.nextInt(avatarIcons.length)),
      avatarColours[r.nextInt(avatarColours.length)],
    );
  }

  static String? pictureHash(String? key) {
    if (key == null || !key.startsWith(_picturePrefix)) return null;
    final hash = key.substring(_picturePrefix.length).split(':').first;
    return RegExp(r'^[0-9a-f]{16}$').hasMatch(hash) ? hash : null;
  }

  final String icon;
  final String colour;

  String get key => '$icon:$colour';
  IconData get iconData => avatarIcons[icon]!;
  Color colorIn(ThemeTokens t) => t.color(Tk.avatar(colour));

  Avatar withIcon(String i) => Avatar(i, colour);
  Avatar withColour(String c) => Avatar(icon, c);

  @override
  bool operator ==(Object other) =>
      other is Avatar && other.icon == icon && other.colour == colour;

  @override
  int get hashCode => Object.hash(icon, colour);
}

class AvatarBadge extends StatelessWidget {
  const AvatarBadge({
    super.key,
    this.userId,
    required this.avatar,
    required this.name,
    this.size = 40,
  });

  final String? userId;
  final String? avatar;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final a = Avatar.parse(avatar);
    final picture = Avatar.pictureHash(avatar);
    final t = context.tokens;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: context.skin.avatarFrame(
        context,
        AvatarData(
          icon: a?.iconData,
          colour: a?.colorIn(t) ?? _fallback(t),
          initial: initial,
          size: size,
          image: picture == null ? null : pictureImage(picture),
        ),
      ),
    );
  }

  Color _fallback(ThemeTokens t) {
    final id = userId;
    if (id == null || id.isEmpty) return t.color(Tk.surfaceAlt);
    return t.color(
      Tk.avatar(avatarColours[_stableHash(id) % avatarColours.length]),
    );
  }
}

int _stableHash(String s) =>
    s.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x3fffffff);

AvatarBadge actorBadge(ActorData a, double size) =>
    AvatarBadge(userId: a.userId, avatar: a.avatar, name: a.name, size: size);

AvatarBadge requesterBadge(QueueEntry e, double size) => AvatarBadge(
  userId: e.requestedByUserId,
  avatar: e.hasRequestedByAvatar() ? e.requestedByAvatar : null,
  name: requesterName(e),
  size: size,
);

AvatarBadge? recipientBadge(QueueEntry e, double size) {
  final name = recipientName(e);
  if (name == null) return null;
  return AvatarBadge(
    userId: e.dedicatedToUserId,
    avatar: e.hasDedicatedToAvatar() ? e.dedicatedToAvatar : null,
    name: name,
    size: size,
  );
}

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({super.key, required this.value, required this.onChanged});

  final Avatar value;
  final ValueChanged<Avatar> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final t = context.tokens;
    final selected = value.colorIn(t);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final MapEntry(key: name, value: icon) in avatarIcons.entries)
              IconButton(
                key: Key('avatar-icon-$name'),
                tooltip: name.replaceAll('_', ' '),
                isSelected: value.icon == name,
                style: IconButton.styleFrom(
                  backgroundColor: value.icon == name ? selected : null,
                  foregroundColor: value.icon == name
                      ? foregroundOn(selected, t)
                      : colors.onSurfaceVariant,
                ),
                icon: Icon(icon),
                onPressed: () => onChanged(value.withIcon(name)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in avatarColours)
              Semantics(
                button: true,
                selected: value.colour == name,
                label: name,
                child: InkWell(
                  key: Key('avatar-colour-$name'),
                  customBorder: const CircleBorder(),
                  onTap: () => onChanged(value.withColour(name)),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: t.color(Tk.avatar(name)),
                      shape: BoxShape.circle,
                      border: value.colour == name
                          ? Border.all(color: colors.onSurface, width: 3)
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
