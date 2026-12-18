import 'dart:math';

import '../protocol/protocol.dart' as pb;

enum EventPhase { active, upcoming, past, disabled }

const monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Wall-clock times in the room's zone live in UTC-flagged DateTimes so no device zone shifts them.
DateTime civil(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day, d.hour, d.minute);

DateTime civilNow() => civil(DateTime.now());

DateTime? parseLocal(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$').firstMatch(s);
  if (m == null) return null;
  final f = [for (var i = 1; i <= 5; i++) int.parse(m[i]!)];
  return DateTime.utc(f[0], f[1], f[2], f[3], f[4]);
}

String formatLocal(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}'
    'T${_two(d.hour)}:${_two(d.minute)}';

String _two(int n) => n.toString().padLeft(2, '0');

String describeLocal(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1]} '
    '${d.year} ${_two(d.hour)}:${_two(d.minute)}';

String describeMonthDay(pb.MonthDay md) =>
    '${md.day} ${monthNames[md.month - 1]}';

(DateTime, DateTime)? onceSpan(pb.EventSpan s) {
  final from = parseLocal(s.startsLocal), until = parseLocal(s.endsLocal);
  if (from != null && until != null) return (from, until);
  if (s.startsAtUnixMs == 0) return null;
  return (
    civil(DateTime.fromMillisecondsSinceEpoch(s.startsAtUnixMs.toInt())),
    civil(DateTime.fromMillisecondsSinceEpoch(s.endsAtUnixMs.toInt())),
  );
}

/// Civil spans [start, end) touching the years around civil [now]; a yearly window's last day is included.
List<(DateTime, DateTime)> occurrences(
  pb.RoomEvent e,
  DateTime now, {
  int? lastYear,
}) {
  if (e.hasOnce()) return [?onceSpan(e.once)];
  if (!e.hasYearly()) return const [];
  final w = e.yearly;
  final wraps =
      w.end.month * 100 + w.end.day < w.start.month * 100 + w.start.day;
  return [
    for (var y = now.year - 1; y <= (lastYear ?? now.year + 1); y++)
      (
        DateTime.utc(y, w.start.month, w.start.day),
        DateTime.utc(wraps ? y + 1 : y, w.end.month, w.end.day + 1),
      ),
  ];
}

EventPhase eventPhase(pb.RoomEvent e, Set<String> active, DateTime now) {
  if (!e.enabled) return EventPhase.disabled;
  if (active.contains(e.id)) return EventPhase.active;
  return occurrences(e, now).any((o) => o.$2.isAfter(now))
      ? EventPhase.upcoming
      : EventPhase.past;
}

DateTime? nextStart(pb.RoomEvent e, DateTime now) {
  DateTime? best;
  for (final (s, _) in occurrences(e, now)) {
    if (s.isAfter(now) && (best == null || s.isBefore(best))) best = s;
  }
  return best;
}

String scheduleSummary(pb.RoomEvent e) {
  if (e.hasYearly()) {
    return 'Every year · ${describeMonthDay(e.yearly.start)} → '
        '${describeMonthDay(e.yearly.end)}';
  }
  final span = e.hasOnce() ? onceSpan(e.once) : null;
  if (span == null) return 'No schedule';
  return 'Once · ${describeLocal(span.$1)} → ${describeLocal(span.$2)}';
}

/// Whether the two can still be on together after [now].
bool overlaps(pb.RoomEvent a, pb.RoomEvent b, DateTime now) {
  var last = now.year + 1;
  for (final e in [a, b]) {
    if (e.hasOnce()) {
      if (onceSpan(e.once) case (_, final end)) last = max(last, end.year);
    }
  }
  for (final (s1, e1) in occurrences(a, now, lastYear: last)) {
    for (final (s2, e2) in occurrences(b, now, lastYear: last)) {
      final end = e1.isBefore(e2) ? e1 : e2;
      if (s1.isBefore(e2) && s2.isBefore(e1) && end.isAfter(now)) return true;
    }
  }
  return false;
}

/// The event applied last, as the server resolves ties: higher priority, then the lower id.
bool winsOver(pb.RoomEvent a, pb.RoomEvent b) => a.priority != b.priority
    ? a.priority > b.priority
    : a.id.compareTo(b.id) < 0;

String slugFor(String name) {
  final s = name
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return s.length > 40 ? s.substring(0, 40) : s;
}

bool validSlug(String s) => RegExp(r'^[a-z0-9][a-z0-9-]{0,39}$').hasMatch(s);
