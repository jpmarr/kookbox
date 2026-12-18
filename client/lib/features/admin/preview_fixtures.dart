import '../../protocol/protocol.dart';

QueueEntry sampleEntry(
  String id,
  String title,
  String artist, {
  String? by,
  String dedication = '',
  String art = '',
}) => QueueEntry(
  id: id,
  track: Track(
    ref: TrackRef(source: 'local', id: id),
    title: title,
    artist: artist,
    album: 'Demo',
    durationMs: 214000,
    artUrl: art,
  ),
  requestedByUserId: by == null ? null : 'demo:$by',
  requestedByName: by,
  dedication: dedication,
);

const sampleCovers = {
  'Sunset': 'asset:assets/demo/cover-sunset.png',
  'Ocean': 'asset:assets/demo/cover-ocean.png',
  'Citrus': 'asset:assets/demo/cover-citrus.png',
};

final samplePlaying = sampleEntry(
  'np',
  'Gel Highlights',
  'The Specular Band',
  by: 'Ana',
  dedication: 'for the night shift',
  art: sampleCovers['Sunset']!,
);

final sampleQueue = [
  sampleEntry(
    'q1',
    'Soft Gradient',
    'Noise Floor',
    by: 'Ben',
    art: sampleCovers['Ocean']!,
  ),
  sampleEntry('q2', 'Scanline Lullaby', 'CRT Dreams'),
  sampleEntry(
    'q3',
    'Album Art Accent',
    'Dominant Colour',
    by: 'Cat',
    art: sampleCovers['Citrus']!,
  ),
];
