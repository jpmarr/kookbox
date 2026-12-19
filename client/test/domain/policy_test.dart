import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/policy.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;

const office =
    'Mon-Fri;08:00-17:29;allow,2,60|;;allow|Mon-Fri;00:00-07:59;disallow';

void main() {
  group('legacy', () {
    test('parses the documented example', () {
      final rules = parseLegacy('Mon-Fri;08:00-17:30;allow,2,60|;;disallow');
      expect(rules, [
        const TimeRule(
          days: workdays,
          from: 480,
          to: 17 * 60 + 31,
          count: 2,
          windowMinutes: 60,
        ),
        const TimeRule(deny: true),
      ]);
    });

    test('accepts both allow spellings and deny', () {
      for (final s in ['allow', 'allowed', 'ALLOW']) {
        expect(parseLegacy(';;$s').single.deny, isFalse, reason: s);
      }
      for (final s in ['disallow', 'deny']) {
        expect(parseLegacy(';;$s').single.deny, isTrue, reason: s);
      }
    });

    test('day forms', () {
      int days(String s) => parseLegacy('$s;;allow').single.days;
      expect(days('Fri-Mon'), 1 << 5 | 1 << 6 | 1 | 1 << 1);
      expect(days('weekdays'), workdays);
      expect(days('Weekend'), weekend);
      expect(days('monday,Wed'), 1 << 1 | 1 << 3);
    });

    test('round-trips through the format', () {
      for (final s in [
        office,
        'Fri;22:00-01:59;disallow|;;allow',
        'Mon,Wed,Sat;;allow,10,1440',
        ';00:00-23:59;allow',
      ]) {
        final rules = parseLegacy(s);
        expect(parseLegacy(formatLegacy(rules)), rules, reason: s);
      }
      expect(formatLegacy(parseLegacy(office)), office);
    });

    test('end minutes are inclusive', () {
      final r = parseLegacy('Mon;08:00-17:30;allow').single;
      expect(r.to, 17 * 60 + 31);
      expect(
        formatLegacy([const TimeRule(from: 480, to: 1050)]),
        ';08:00-17:29;allow',
      );
      expect(parseLegacy(';08:00-23:59;deny').single.to, dayMinutes);
    });

    test('rejects bad input', () {
      for (final s in [
        '',
        'Xyz;;allow',
        'Mon;25:00-26:00;allow',
        'Mon;08:00;allow',
        ';;allow,2',
        ';;disallow,2,60',
        ';;maybe',
        'Mon;;allow;extra',
        ';;allow,0,60',
        ';;allow,2,0',
        ';;allow,2,1441',
        'Mon-;;allow',
        ';8:0-9:00;allow',
      ]) {
        expect(
          () => parseLegacy(s),
          throwsA(isA<LegacyFormatException>()),
          reason: s,
        );
      }
    });
  });

  test('proto round trip', () {
    final rules = parseLegacy(office);
    final spec = rulesToProto(rules);
    expect(spec.rules[1].hasFromMinute(), isFalse);
    expect(spec.rules[1].days, isEmpty);
    expect(spec.rules[0].days.first, pb.Weekday.WEEKDAY_MONDAY);
    expect(rulesFromProto(spec), rules);
    final sunday = rulesToProto([const TimeRule(days: 1, deny: true)]);
    expect(sunday.rules.single.days, [pb.Weekday.WEEKDAY_SUNDAY]);
    expect(rulesFromProto(sunday).single.days, 1);
  });

  test('validate', () {
    expect(validateRules(const []), isNotNull);
    expect(validateRules(const [TimeRule()]), isNull);
    expect(validateRules(const [TimeRule(days: 0)]), contains('day'));
    expect(
      validateRules(const [TimeRule(count: 0, windowMinutes: 60)]),
      contains('Rule 1'),
    );
    expect(
      validateRules(const [TimeRule(count: 2, windowMinutes: 1441)]),
      isNotNull,
    );
  });

  group('timeline', () {
    test('the mockup week', () {
      final week = weekSpans(parseLegacy(office));
      final mon = week[1];
      expect(mon.map((s) => (s.from, s.to, s.kind)), [
        (0, 480, SpanKind.denied),
        (480, 1050, SpanKind.limited),
        (1050, dayMinutes, SpanKind.allowed),
      ]);
      expect(mon[1].label, '2 / hour');
      expect(week[6].single.kind, SpanKind.allowed);
    });

    test('an overnight rule spills into the next day', () {
      final week = weekSpans(parseLegacy('Fri;22:00-01:59;disallow|;;allow'));
      expect(week[5].last.from, 22 * 60);
      expect(week[5].last.kind, SpanKind.denied);
      expect(week[6].first.to, 120);
      expect(week[6].first.kind, SpanKind.denied);
      expect(week[4].single.kind, SpanKind.allowed);
    });

    test('equal ends run all day; uncovered time is denied', () {
      final week = weekSpans(const [
        TimeRule(days: 1 << 1, from: 600, to: 600),
      ]);
      expect(week[1].map((s) => s.kind), [SpanKind.denied, SpanKind.allowed]);
      expect(week[2].map((s) => s.kind), [SpanKind.allowed, SpanKind.denied]);
      expect(week[3].single.kind, SpanKind.denied);
    });

    test('specificity: a single day beats a range, then the earlier rule', () {
      final rules = parseLegacy('Mon-Wed;;allow|Mon;;deny');
      expect(winnerAt(rules, 1, 600), 1);
      final tie = parseLegacy(';;allow|;;deny');
      expect(winnerAt(tie, 1, 600), 0);
      final narrow = parseLegacy(';;allow|;10:00-10:59;deny');
      expect(winnerAt(narrow, 1, 630), 1);
    });
  });

  test('labels', () {
    expect(daysLabel(allDays), 'Every day');
    expect(daysLabel(workdays), 'Mon–Fri');
    expect(daysLabel(1 | 1 << 3), 'Wed, Sun');
    expect(perLabel(2, 60), '2 / hour');
    expect(perLabel(3, 30), '3 / 30 min');
    expect(perLabel(5, dayMinutes), '5 / day');
  });
}
