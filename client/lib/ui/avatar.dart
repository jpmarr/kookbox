import 'dart:math';

import 'package:material_ui/material_ui.dart';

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

const avatarColours = <String, Color>{
  'red': Colors.red,
  'orange': Colors.orange,
  'amber': Colors.amber,
  'green': Colors.green,
  'teal': Colors.teal,
  'blue': Colors.blue,
  'indigo': Colors.indigo,
  'pink': Colors.pink,
};

class Avatar {
  const Avatar(this.icon, this.colour);

  static Avatar? parse(String? key) {
    final parts = key?.split(':');
    if (parts == null || parts.length != 2) return null;
    if (!avatarIcons.containsKey(parts[0])) return null;
    if (!avatarColours.containsKey(parts[1])) return null;
    return Avatar(parts[0], parts[1]);
  }

  static Avatar random([Random? random]) {
    final r = random ?? Random();
    return Avatar(
      avatarIcons.keys.elementAt(r.nextInt(avatarIcons.length)),
      avatarColours.keys.elementAt(r.nextInt(avatarColours.length)),
    );
  }

  final String icon;
  final String colour;

  String get key => '$icon:$colour';
  IconData get iconData => avatarIcons[icon]!;
  Color get color => avatarColours[colour]!;

  Avatar withIcon(String i) => Avatar(i, colour);
  Avatar withColour(String c) => Avatar(icon, c);

  @override
  bool operator ==(Object other) =>
      other is Avatar && other.icon == icon && other.colour == colour;

  @override
  int get hashCode => Object.hash(icon, colour);
}

Color _foregroundOn(Color bg) =>
    ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
    ? Colors.white
    : Colors.black;

class AvatarBadge extends StatelessWidget {
  const AvatarBadge({
    super.key,
    required this.avatar,
    required this.name,
    this.size = 40,
  });

  final String? avatar;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final a = Avatar.parse(avatar);
    final colors = Theme.of(context).colorScheme;
    final bg = a?.color ?? colors.secondaryContainer;
    final fg = a == null ? colors.onSecondaryContainer : _foregroundOn(bg);
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: bg,
        foregroundColor: fg,
        child: a == null
            ? Text(initial, style: TextStyle(fontSize: size * 0.45))
            : Icon(a.iconData, size: size * 0.55),
      ),
    );
  }
}

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({super.key, required this.value, required this.onChanged});

  final Avatar value;
  final ValueChanged<Avatar> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
                  backgroundColor: value.icon == name ? value.color : null,
                  foregroundColor: value.icon == name
                      ? _foregroundOn(value.color)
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
            for (final MapEntry(key: name, value: color)
                in avatarColours.entries)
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
                      color: color,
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
