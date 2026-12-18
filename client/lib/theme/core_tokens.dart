import 'tokens.dart';

abstract final class Tk {
  static const brightness = 'brightness';
  static const background = 'color.background';
  static const backgroundAlt = 'color.backgroundAlt';
  static const surface = 'color.surface';
  static const surfaceAlt = 'color.surfaceAlt';
  static const onSurface = 'color.onSurface';
  static const muted = 'color.muted';
  static const outline = 'color.outline';
  static const accent = 'color.accent';
  static const onAccent = 'color.onAccent';
  static const danger = 'color.danger';
  static const balloon = 'color.balloon';
  static const onBalloon = 'color.onBalloon';
  static const radiusTile = 'radius.tile';
  static const radiusPanel = 'radius.panel';
  static const spaceUnit = 'space.unit';
  static const elevation = 'elevation';
  static const artAccent = 'art.accent';
  static const soundVolume = 'sound.volume';

  static String avatar(String name) => 'avatar.$name';
  static String sound(SoundSlot slot) => 'sound.${slot.name}';
}

enum SoundSlot { request, pollStart, pollEnd, track, event }

const cueSounds = ['chime', 'ding', 'pop', 'whoosh', 'jingle', 'sleigh-bell'];

const soundOff = 'off';

final soundDefaults = <String, Object>{
  for (final slot in SoundSlot.values) Tk.sound(slot): soundOff,
  Tk.soundVolume: .6,
};

const avatarColourNames = [
  'red',
  'orange',
  'amber',
  'green',
  'teal',
  'blue',
  'indigo',
  'pink',
];

const paletteKeys = [
  Tk.brightness,
  Tk.background,
  Tk.backgroundAlt,
  Tk.surface,
  Tk.surfaceAlt,
  Tk.onSurface,
  Tk.muted,
  Tk.outline,
  Tk.accent,
  Tk.onAccent,
  Tk.danger,
  Tk.balloon,
  Tk.onBalloon,
];

final coreTokenSpecs = <TokenSpec>[
  const TokenSpec.choice(Tk.brightness, ['light', 'dark']),
  for (final key in const [
    Tk.background,
    Tk.backgroundAlt,
    Tk.surface,
    Tk.surfaceAlt,
    Tk.onSurface,
    Tk.muted,
    Tk.outline,
    Tk.accent,
    Tk.onAccent,
    Tk.danger,
    Tk.balloon,
    Tk.onBalloon,
  ])
    TokenSpec.color(key),
  const TokenSpec.number(Tk.radiusTile, min: 0, max: 48),
  const TokenSpec.number(Tk.radiusPanel, min: 0, max: 48),
  const TokenSpec.number(Tk.spaceUnit, min: 2, max: 16),
  const TokenSpec.number(Tk.elevation, min: 0, max: 24),
  const TokenSpec.flag(Tk.artAccent),
  for (final name in avatarColourNames) TokenSpec.color(Tk.avatar(name)),
  for (final slot in SoundSlot.values)
    TokenSpec.choice(Tk.sound(slot), const [soundOff, ...cueSounds]),
  const TokenSpec.number(Tk.soundVolume, min: 0, max: 1),
];
