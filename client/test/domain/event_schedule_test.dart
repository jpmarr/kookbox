import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/event_schedule.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;

pb.RoomEvent yearly(String id, (int, int) from, (int, int) to, {int p = 0}) =>
    pb.RoomEvent(
      id: id,
      priority: p,
      enabled: true,
      yearly: pb.YearlyWindow(
        start: pb.MonthDay(month: from.$1, day: from.$2),
        end: pb.MonthDay(month: to.$1, day: to.$2),
      ),
    );

pb.RoomEvent once(String id, String from, String to, {int p = 0}) =>
    pb.RoomEvent(
      id: id,
      priority: p,
      enabled: true,
      once: pb.EventSpan(startsLocal: from, endsLocal: to),
    );

void main() {
  final now = DateTime.utc(2026, 12, 18, 12);

  test('local times round-trip and reject other shapes', () {
    expect(formatLocal(parseLocal('2027-03-28T01:30')!), '2027-03-28T01:30');
    expect(parseLocal('2027-03-28 01:30'), isNull);
    expect(parseLocal('2027-03-28T01:30:00'), isNull);
  });

  test('once spans prefer the wall-clock fields', () {
    final s = onceSpan(
      pb.EventSpan(
        startsAtUnixMs: Int64(1),
        endsAtUnixMs: Int64(2),
        startsLocal: '2026-12-31T20:00',
        endsLocal: '2027-01-01T02:00',
      ),
    )!;
    expect(s.$1, DateTime.utc(2026, 12, 31, 20));
    expect(s.$2, DateTime.utc(2027, 1, 1, 2));
    expect(onceSpan(pb.EventSpan()), isNull);
  });

  test('a yearly window includes its last day and may wrap the year', () {
    final xmas = yearly('x', (12, 1), (12, 26));
    expect(
      occurrences(xmas, now),
      contains((DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 27))),
    );
    final winter = yearly('w', (12, 20), (1, 5));
    expect(
      occurrences(winter, now),
      contains((DateTime.utc(2026, 12, 20), DateTime.utc(2027, 1, 6))),
    );
  });

  test('phases', () {
    final past = once('p', '2026-01-01T00:00', '2026-01-02T00:00');
    final soon = once('s', '2026-12-31T20:00', '2027-01-01T02:00');
    expect(eventPhase(past, {}, now), EventPhase.past);
    expect(eventPhase(soon, {}, now), EventPhase.upcoming);
    expect(eventPhase(soon, {'s'}, now), EventPhase.active);
    expect(eventPhase(soon..enabled = false, {'s'}, now), EventPhase.disabled);
    expect(
      eventPhase(yearly('y', (3, 1), (3, 2)), {}, now),
      EventPhase.upcoming,
    );
  });

  test('next start skips a running occurrence', () {
    expect(
      nextStart(yearly('x', (12, 1), (12, 26)), now),
      DateTime.utc(2027, 12, 1),
    );
  });

  test('summaries', () {
    expect(
      scheduleSummary(yearly('x', (12, 1), (12, 26))),
      'Every year · 1 Dec → 26 Dec',
    );
    expect(
      scheduleSummary(once('n', '2026-12-31T20:00', '2027-01-01T02:00')),
      'Once · Thu 31 Dec 2026 20:00 → Fri 1 Jan 2027 02:00',
    );
    expect(scheduleSummary(pb.RoomEvent()), 'No schedule');
  });

  test('overlaps, including across the new year', () {
    final xmas = yearly('x', (12, 1), (12, 26));
    final nye = once('n', '2026-12-31T20:00', '2027-01-01T02:00');
    final winter = yearly('w', (12, 20), (1, 5));
    expect(overlaps(xmas, nye, now), isFalse);
    expect(overlaps(winter, nye, now), isTrue);
    expect(overlaps(xmas, winter, now), isTrue);
    expect(
      overlaps(
        once('a', '2026-12-18T10:00', '2026-12-18T12:00'),
        once('b', '2026-12-18T12:00', '2026-12-18T14:00'),
        now,
      ),
      isFalse,
    );
  });

  test('overlaps look as far ahead as a one-off and ignore the past', () {
    final xmas = yearly('x', (12, 1), (12, 26));
    expect(
      overlaps(xmas, once('f', '2029-12-10T00:00', '2029-12-11T00:00'), now),
      isTrue,
    );
    expect(
      overlaps(xmas, once('p', '2025-12-10T00:00', '2025-12-11T00:00'), now),
      isFalse,
    );
  });

  test('the winner matches the server: priority, then the lower id', () {
    expect(
      winsOver(yearly('b', (1, 1), (1, 2), p: 5), yearly('a', (1, 1), (1, 2))),
      isTrue,
    );
    expect(
      winsOver(yearly('a', (1, 1), (1, 2)), yearly('b', (1, 1), (1, 2))),
      isTrue,
    );
    expect(
      winsOver(yearly('b', (1, 1), (1, 2)), yearly('a', (1, 1), (1, 2))),
      isFalse,
    );
  });

  test('slugs', () {
    expect(slugFor('  New Year’s Eve!! '), 'new-year-s-eve');
    expect(validSlug('new-year'), isTrue);
    expect(validSlug('-new'), isFalse);
    expect(validSlug('a' * 41), isFalse);
    expect(slugFor('x' * 60).length, 40);
  });
}
