import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart';
import '../../domain/room_strip.dart';
import '../../skin/registry.dart';
import '../../skin/skin.dart';

const christmas = {
  'neo-gel': EventInput(
    id: 'christmas',
    priority: 10,
    patch: {
      'brightness': 'dark',
      'color.background': '#070B1A',
      'color.backgroundAlt': '#0E1530',
      'color.surface': '#121A33',
      'color.surfaceAlt': '#1C2747',
      'color.outline': '#2E3B5E',
      'color.onSurface': '#F2F6FF',
      'color.muted': '#A7B3CC',
      'color.accent': '#FF4058',
      'color.onAccent': '#1A0006',
      'art.accent': false,
      'color.accentAlt': '#FFD36B',
      'color.balloon': '#FFD36B',
      'color.onBalloon': '#332400',
      'color.keep': '#5BE0A0',
      'bg.blob1': '#8C5A96FF',
      'bg.blob2': '#73DC283C',
      'bg.blob3': '#59C8E6FF',
      'bg.artTint': false,
      'gel.gloss': 1.0,
      'gel.frost': 1.0,
      'sound.event': 'sleigh-bell',
      'sound.request': 'jingle',
    },
    fx: {FxSlot.snow},
  ),
  'minimal': EventInput(
    id: 'christmas',
    priority: 10,
    patch: {
      'color.accent': '#1B6B35',
      'color.onAccent': '#FFFFFF',
      'art.accent': false,
      'sound.event': 'sleigh-bell',
      'sound.request': 'jingle',
    },
  ),
};

const sampleAli = ActorData(name: 'Ali', avatar: 'favorite:pink');
const sampleSam = ActorData(name: 'Sam', avatar: 'headphones:teal');

List<ToastData> toastSamples(VoidCallback onAction) => [
  const ToastData.rich(
    [
      TextRun('Ali', strong: true),
      TextRun(' requested '),
      TextRun('Dreams', strong: true),
    ],
    actor: sampleAli,
    detail: 'Fleetwood Mac',
    position: 1,
    count: 3,
  ),
  const ToastData.rich(
    [
      TextRun('Ali', strong: true),
      TextRun(' requested '),
      TextRun('Heart of Glass', strong: true),
    ],
    actor: sampleAli,
    detail: '“This one\'s for you…”',
  ),
  ToastData.rich(
    const [
      TextRun('Sam', strong: true),
      TextRun(' wants to skip '),
      TextRun('Midnight City', strong: true),
    ],
    kind: ToastKind.vote,
    actor: sampleSam,
    detail: 'Keep it or skip it?',
    actions: [
      ToastAction('Keep', onAction, tone: ToastActionTone.keep),
      ToastAction('Skip', onAction, tone: ToastActionTone.skip),
    ],
  ),
  const ToastData.rich([
    TextRun("Couldn't play "),
    TextRun('Teardrop', strong: true),
  ], kind: ToastKind.error),
];

const statusSamples = [
  StatusData(glyph: StatusGlyph.pause, actor: sampleSam),
  StatusData(glyph: StatusGlyph.volume, label: '40 %', actor: sampleAli),
  StatusData(glyph: StatusGlyph.stall, label: 'Buffering…'),
];

const stripSamples = [
  StripLine(StripIcon.timer, [
    TextRun('2', strong: true),
    TextRun(' of 5 requests left · another in '),
    TextRun('12:34', strong: true),
  ]),
  StripLine(StripIcon.timer, [
    TextRun('You can request in '),
    TextRun('4:05', strong: true),
  ], tone: StripTone.warning),
  StripLine(StripIcon.open, [
    TextRun('Unlimited requests until '),
    TextRun('5:30 PM', strong: true),
  ]),
  StripLine(StripIcon.banned, [
    TextRun("You're banned until "),
    TextRun('9:00 PM', strong: true),
  ], tone: StripTone.danger),
  StripLine(
    StripIcon.offline,
    [TextRun('Connection lost · retrying in '), TextRun('0:07', strong: true)],
    tone: StripTone.warning,
    action: StripAction.retry,
  ),
];
